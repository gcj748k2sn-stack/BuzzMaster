import Foundation

/// One question in Live mode: who may buzz, who answers, who was wrong.
///
/// Times are seconds on one steady clock. They are passed in, so tests need no waiting.
/// The rules are in docs/round-and-live.md.
public struct Round: Equatable {
    /// Presses that arrive this soon after the first one still take part.
    /// The earliest press time wins, not the earliest arrival.
    public static let collectTime: TimeInterval = 0.03

    /// The team that buzzed first and is answering now.
    public struct Answer: Equatable {
        public let team: Int
        /// The block of the slide at the press. It stays, even if the slide changes.
        public let block: Block
        public let started: TimeInterval
        public var deadline: TimeInterval { started + TimeInterval(block.seconds) }
        public func remaining(at now: TimeInterval) -> TimeInterval { max(0, deadline - now) }
    }

    public enum Lock: Equatable {
        case untilReset
        case until(TimeInterval)
    }

    public enum Event: Equatable {
        case first(team: Int)
        case timeUp(team: Int)
    }

    /// What a buzzer's light ring shows, see buzzer-lights in docs/protocol.md.
    public enum Light: Equatable {
        case passive  // dim blue: nobody can buzz on this slide
        case open  // white: may buzz
        case first(deadline: TimeInterval?)  // green, runs down until the deadline; nil is full
        case otherFirst  // red: another team was first
        case locked  // red until Reset
        case fading(until: TimeInterval)  // red, fades out, then open again
    }

    private struct Press: Equatable {
        let team: Int
        let time: TimeInterval
        let block: Block
    }

    public let teams: [Int]
    public private(set) var answer: Answer?
    /// The team that was right. Nobody can buzz until Reset.
    public private(set) var winner: Int?
    public private(set) var locks: [Int: Lock] = [:]
    private var presses: [Press] = []
    private var collectingSince: TimeInterval?
    private var judgedSlide: Slide.ID?

    public init(teams: [Int]) {
        self.teams = teams
    }

    /// Right, or every team locked until Reset.
    public var isClosed: Bool {
        winner != nil || (!teams.isEmpty && teams.allSatisfy { locks[$0] == .untilReset })
    }

    public func isLocked(_ team: Int, at time: TimeInterval) -> Bool {
        switch locks[team] {
        case nil: return false
        case .untilReset: return true
        case .until(let end): return time < end
        }
    }

    /// A buzzer was pressed. `block` is the block of the current slide, nil if it has none.
    public mutating func press(team: Int, at time: TimeInterval, arrived now: TimeInterval, block: Block?) {
        guard let block, teams.contains(team), answer == nil, !isClosed, !isLocked(team, at: time) else { return }
        if let earlier = presses.firstIndex(where: { $0.team == team }) {
            if presses[earlier].time <= time { return }
            presses.remove(at: earlier)
        }
        presses.append(Press(team: team, time: time, block: block))
        if collectingSince == nil { collectingSince = now }
    }

    /// Call this often. Picks the first team once presses are collected, and ends the answer when time is up.
    public mutating func update(now: TimeInterval) -> Event? {
        if let since = collectingSince, now >= since + Self.collectTime {
            collectingSince = nil
            let first = presses.min { $0.time < $1.time }
            presses = []
            if let first {
                answer = Answer(team: first.team, block: first.block, started: now)
                return .first(team: first.team)
            }
        }
        if let answer, now >= answer.deadline {
            wrong(now: now)
            return .timeUp(team: answer.team)
        }
        return nil
    }

    /// Ends the answer as right. Returns who gets how many points.
    /// `slide` is the slide shown now: the lights keep showing the winner until it changes.
    public mutating func right(on slide: Slide.ID? = nil) -> (team: Int, points: Int)? {
        guard let answer else { return nil }
        self.answer = nil
        winner = answer.team
        judgedSlide = slide
        return (answer.team, answer.block.points)
    }

    /// Ends the answer as wrong; the others may buzz again. Time up counts as wrong.
    public mutating func wrong(now: TimeInterval) {
        guard let answer else { return }
        self.answer = nil
        locks[answer.team] = answer.block.lockSeconds.map { .until(now + TimeInterval($0)) } ?? .untilReset
    }

    /// Opens the round for every team. Never changes points.
    public mutating func reset() {
        self = Round(teams: teams)
    }

    /// What the buzzer of a team shows. `slide` is the slide shown now.
    public func light(for team: Int, at now: TimeInterval, slide: Slide?) -> Light {
        if let answer {
            return answer.team == team ? .first(deadline: answer.deadline) : .otherFirst
        }
        if let winner, slide?.id == judgedSlide {
            return winner == team ? .first(deadline: nil) : .otherFirst
        }
        switch locks[team] {
        case .untilReset: return .locked
        case .until(let end) where now < end: return .fading(until: end)
        default: break
        }
        return !isClosed && slide?.block != nil ? .open : .passive
    }
}
