import Foundation

/// A team with its buzzer number (1 to 10) and its points.
/// Teams are kept once for all shows, not inside a show.
public struct Team: Codable, Equatable, Identifiable {
    public static let numbers = 1...10
    public static let pointsAllowed = -99_999...99_999

    public var number: Int
    public var name: String
    public var points: Int
    public var id: Int { number }

    public init(number: Int, name: String? = nil, points: Int = 0) {
        self.number = number
        self.name = name ?? "Team \(number)"
        self.points = points
    }
}

/// The teams, in one small JSON file.
public struct TeamStore {
    public let file: URL

    public init(file: URL) { self.file = file }

    /// Always ten teams, numbered 1 to 10. A missing or damaged file gives the plain ones.
    public func load() -> [Team] {
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Team].self, from: $0) } ?? []
        return Team.numbers.map { number in
            var team = saved.first { $0.number == number } ?? Team(number: number)
            if team.name.trimmingCharacters(in: .whitespaces).isEmpty { team.name = "Team \(number)" }
            team.points = team.points.limited(to: Team.pointsAllowed)
            return team
        }
    }

    public func save(_ teams: [Team]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(teams).write(to: file, options: .atomic)
    }
}
