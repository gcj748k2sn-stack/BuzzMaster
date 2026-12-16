import AppKit
import BuzzMasterCore
import ImageIO

/// A drawn slide, or the reason why it cannot be shown.
enum SlidePicture: @unchecked Sendable {
    case image(CGImage)
    case problem(String)
}

/// Turns PDF pages and image files into pictures, in the background.
///
/// `picture` answers at once: with the picture if it is ready, otherwise with
/// nil. When it is ready, `version` changes and the views ask again.
@MainActor
final class Renderer: ObservableObject {
    nonisolated static let imageTypes: Set<String> = ["png", "jpg", "jpeg", "gif", "bmp", "webp", "tif", "tiff", "heic"]

    @Published private(set) var version = 0

    private struct Key: Hashable {
        let path: String
        let page: Int?
        let width: Int
        let height: Int
        let stamp: String
    }

    private let limit: Int
    private var ready: [Key: SlidePicture] = [:]
    private var order: [Key] = []  // oldest first
    private var waiting: Set<Key> = []
    private let worker = PictureWorker()

    init(limit: Int) { self.limit = limit }

    nonisolated static func canShow(_ path: String) -> Bool {
        isPDF(path) || imageTypes.contains((path as NSString).pathExtension.lowercased())
    }

    nonisolated static func isPDF(_ path: String) -> Bool {
        (path as NSString).pathExtension.lowercased() == "pdf"
    }

    /// `size` is in pixels, not points.
    func picture(_ path: String, page: Int?, size: CGSize) -> SlidePicture? {
        let key = Key(path: path, page: page, width: Int(size.width), height: Int(size.height), stamp: Self.stamp(path))
        guard key.width > 0, key.height > 0 else { return nil }
        if let picture = ready[key] { return picture }
        guard waiting.insert(key).inserted else { return nil }
        worker.draw(path: path, page: page, width: key.width, height: key.height) { [weak self] picture in
            DispatchQueue.main.async { self?.finish(key, picture) }
        }
        return nil
    }

    private func finish(_ key: Key, _ picture: SlidePicture) {
        waiting.remove(key)
        ready[key] = picture
        order.append(key)
        if order.count > limit {
            ready[order.removeFirst()] = nil
        }
        version += 1
    }

    /// Changes whenever the file on disk changes.
    private static func stamp(_ path: String) -> String {
        guard let info = try? FileManager.default.attributesOfItem(atPath: path) else { return "missing" }
        let date = (info[.modificationDate] as? Date)?.timeIntervalSinceReferenceDate ?? 0
        return "\(date) \(info[.size] ?? 0)"
    }
}

/// Does the drawing, one slide after the other, away from the window.
final class PictureWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "BuzzMaster.pictures", qos: .userInitiated)

    func draw(path: String, page: Int?, width: Int, height: Int, done: @escaping @Sendable (SlidePicture) -> Void) {
        queue.async {
            let box = CGSize(width: width, height: height)
            done(page.map { Self.pdf(path, page: $0, box: box) } ?? Self.image(path, box: box))
        }
    }

    private static func name(_ path: String) -> String { (path as NSString).lastPathComponent }

    /// Opens a PDF, or says why not.
    static func open(_ path: String) -> Result<CGPDFDocument, OpenProblem> {
        guard FileManager.default.fileExists(atPath: path) else {
            return .failure(OpenProblem(text: "File not found: \(name(path))"))
        }
        guard let document = CGPDFDocument(URL(fileURLWithPath: path) as CFURL) else {
            return .failure(OpenProblem(text: "Cannot read \(name(path))"))
        }
        guard document.isUnlocked || document.unlockWithPassword("") else {
            return .failure(OpenProblem(text: "\(name(path)) is password protected"))
        }
        guard document.numberOfPages > 0 else {
            return .failure(OpenProblem(text: "\(name(path)) has no pages"))
        }
        return .success(document)
    }

    struct OpenProblem: Error { let text: String }

    private static func pdf(_ path: String, page number: Int, box: CGSize) -> SlidePicture {
        let document: CGPDFDocument
        switch open(path) {
        case .success(let opened): document = opened
        case .failure(let problem): return .problem(problem.text)
        }
        guard let page = document.page(at: number + 1) else {
            return .problem("\(name(path)) has no page \(number + 1) any more")
        }
        var paper = page.getBoxRect(.cropBox).size
        if page.rotationAngle % 180 != 0 { paper = CGSize(width: paper.height, height: paper.width) }
        guard paper.width > 0, paper.height > 0 else { return .problem("Cannot draw page \(number + 1) of \(name(path))") }
        let scale = min(box.width / paper.width, box.height / paper.height)
        let width = max(1, Int((paper.width * scale).rounded())), height = max(1, Int((paper.height * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return .problem("Cannot draw page \(number + 1) of \(name(path))") }
        // PDF pages have no background of their own.
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.scaleBy(x: CGFloat(width) / paper.width, y: CGFloat(height) / paper.height)
        context.concatenate(page.getDrawingTransform(
            .cropBox, rect: CGRect(origin: .zero, size: paper), rotate: 0, preserveAspectRatio: true
        ))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { return .problem("Cannot draw page \(number + 1) of \(name(path))") }
        return .image(image)
    }

    private static func image(_ path: String, box: CGSize) -> SlidePicture {
        guard FileManager.default.fileExists(atPath: path) else {
            return .problem("File not found: \(name(path))")
        }
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              var width = (info[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              var height = (info[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0
        else { return .problem("Cannot read \(name(path))") }
        // Phone photos store their rotation separately; 5 to 8 are on their side.
        if let turn = (info[kCGImagePropertyOrientation] as? NSNumber)?.intValue, turn >= 5 {
            swap(&width, &height)
        }
        let scale = min(Double(box.width) / width, Double(box.height) / height, 1)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int((max(width, height) * scale).rounded())),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return .problem("Cannot read \(name(path))")
        }
        return .image(image)
    }
}
