import Foundation

/// One page of a PDF (page = 0, 1, ...) or one image (page = nil).
public struct Slide: Codable, Equatable, Identifiable {
    public var id: String
    /// Relative to the show's folder, or a full path if the file lies elsewhere.
    public var file: String
    public var page: Int?
    /// The block this slide belongs to; buzzers work only on slides with a block.
    public var block: Block.ID?

    public init(file: String, page: Int? = nil, block: Block.ID? = nil, id: String = newID()) {
        self.id = id
        self.file = file
        self.page = page
        self.block = block
    }

    public var label: String {
        let name = ((file as NSString).lastPathComponent as NSString).deletingPathExtension
        return page.map { "\(name), page \($0 + 1)" } ?? name
    }
}

/// "Buzzers active": one question, over one or several slides in a row.
public struct Block: Codable, Equatable, Identifiable {
    public static let secondsAllowed = 1...600
    public static let pointsAllowed = 0...1000
    public static let lockAllowed = 1...600
    /// Offered when "locked for some seconds" is chosen.
    public static let lockSuggested = 5

    public var id: String
    /// Time to answer after a team has buzzed.
    public var seconds: Int
    public var points: Int
    /// How long a wrong team cannot buzz: nil means until Reset.
    public var lockSeconds: Int?

    public init(seconds: Int = 15, points: Int = 10, lockSeconds: Int? = nil, id: String = newID()) {
        self.id = id
        self.seconds = seconds
        self.points = points
        self.lockSeconds = lockSeconds
    }
}

/// A slide show. It points to the PDFs and images and never copies or changes them.
public struct Show: Codable, Equatable, Identifiable {
    public static let currentFormat = 3  // 2 added blocks, 3 the lock time of a block
    public static let newTitle = "Untitled show"

    public var format = Show.currentFormat
    public var id: String
    public var title: String
    public var folder: String?
    public var slides: [Slide]
    public var blocks: [Block]

    public init(
        title: String = Show.newTitle, folder: String? = nil, slides: [Slide] = [], blocks: [Block] = [],
        id: String = newID()
    ) {
        self.id = id
        self.title = title
        self.folder = folder
        self.slides = slides
        self.blocks = blocks
    }

    /// Also reads shows from before there were blocks.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        folder = try values.decodeIfPresent(String.self, forKey: .folder)
        slides = try values.decode([Slide].self, forKey: .slides)
        blocks = try values.decodeIfPresent([Block].self, forKey: .blocks) ?? []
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
