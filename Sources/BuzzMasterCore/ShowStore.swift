import Foundation

/// All shows, kept as one small JSON file each.
public struct ShowStore {
    public let folder: URL

    public init(folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    public func file(of show: Show) -> URL {
        folder.appendingPathComponent(show.id + ".json")
    }

    /// Reads every show. Files that cannot be read are reported and left untouched.
    public func loadAll() -> (shows: [Show], problems: [String]) {
        var shows: [Show] = [], problems: [String] = []
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names.sorted() where name.hasSuffix(".json") && !name.hasPrefix(".") {
            do {
                let data = try Data(contentsOf: folder.appendingPathComponent(name))
                // The format comes first: a newer show may look different inside.
                let format = try JSONDecoder().decode(Format.self, from: data).format
                if format > Show.currentFormat {
                    problems.append("\(name): saved by a newer version of BuzzMaster")
                    continue
                }
                let show = try JSONDecoder().decode(Show.self, from: data)
                if show.id + ".json" == name {
                    shows.append(show)
                } else {
                    problems.append("\(name): the file was renamed")
                }
            } catch {
                problems.append("\(name): the file is damaged")
            }
        }
        return (shows.sortedByTitle(), problems)
    }

    /// Writes a new file and then swaps it in, so a crash never leaves half a show.
    public func save(_ show: Show) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(show).write(to: file(of: show), options: .atomic)
    }

    private struct Format: Decodable { let format: Int }
}

extension Array where Element == Show {
    public func sortedByTitle() -> [Show] {
        sorted {
            let order = $0.title.localizedStandardCompare($1.title)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }
}
