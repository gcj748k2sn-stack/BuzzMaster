import Foundation

/// One page of a PDF (page = 0, 1, ...) or one image (page = nil).
public struct Slide: Codable, Equatable, Identifiable {
    public var id: String
    /// Relative to the show's folder, or a full path if the file lies elsewhere.
    public var file: String
    public var page: Int?

    public init(file: String, page: Int? = nil, id: String = newID()) {
        self.id = id
        self.file = file
        self.page = page
    }

    public var label: String {
        let name = ((file as NSString).lastPathComponent as NSString).deletingPathExtension
        return page.map { "\(name), page \($0 + 1)" } ?? name
    }
}

/// A slide show. It points to the PDFs and images and never copies or changes them.
public struct Show: Codable, Equatable, Identifiable {
    public static let currentFormat = 1
    public static let newTitle = "Untitled show"

    public var format = Show.currentFormat
    public var id: String
    public var title: String
    public var folder: String?
    public var slides: [Slide]

    public init(title: String = Show.newTitle, folder: String? = nil, slides: [Slide] = [], id: String = newID()) {
        self.id = id
        self.title = title
        self.folder = folder
        self.slides = slides
    }

    public func path(of slide: Slide) -> String {
        guard let folder, !slide.file.hasPrefix("/") else { return slide.file }
        return (folder as NSString).appendingPathComponent(slide.file)
    }

    /// How a file is written into the show: short if it lies inside the folder.
    public func storedName(_ path: String) -> String {
        guard let folder else { return path }
        let start = folder.hasSuffix("/") ? folder : folder + "/"
        return path.hasPrefix(start) ? String(path.dropFirst(start.count)) : path
    }

    /// Links another folder without losing slides.
    ///
    /// If the new folder has the same file, it is used (the folder was moved).
    /// Otherwise the slide keeps pointing to its old file.
    public mutating func link(
        folder new: String,
        exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        let paths = slides.map { slide -> String in
            let moved = (new as NSString).appendingPathComponent(slide.file)
            return !slide.file.hasPrefix("/") && exists(moved) ? moved : path(of: slide)
        }
        folder = new
        for (index, path) in paths.enumerated() {
            slides[index].file = storedName(path)
        }
    }
}

public func newID() -> String {
    String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
}
