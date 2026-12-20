import XCTest
@testable import BuzzMasterCore

final class RoundTests: XCTestCase {
    private let block = Block(seconds: 15, points: 10, id: "a")
    private let timed = Block(seconds: 15, points: 20, lockSeconds: 5, id: "t")
    private var round = Round(teams: Array(1...4))

    /// Presses team `team` at time `time`; it arrives at the same moment.
    private func press(_ team: Int, _ time: TimeInterval, block: Block? = nil) {
        round.press(team: team, at: time, arrived: time, block: block ?? self.block)
    }

    func testEarliestPressTimeWinsNotArrival() {
        round.press(team: 2, at: 10.000, arrived: 10.000, block: block)
        round.press(team: 3, at: 9.990, arrived: 10.020, block: block)  // pressed earlier, radio was slower
        XCTAssertNil(round.update(now: 10.025), "still collecting")
        XCTAssertEqual(round.update(now: 10.031), .first(team: 3))
        XCTAssertEqual(round.answer?.team, 3)
        XCTAssertEqual(round.answer?.started, 10.031)
        press(2, 10.05)
        XCTAssertNil(round.update(now: 11), "others are locked while a team answers")
        XCTAssertEqual(round.answer?.team, 3)
    }

    func testPressesCountOnlyOnSlidesWithABlock() {
        round.press(team: 1, at: 1, arrived: 1, block: nil)
        XCTAssertNil(round.update(now: 2))
        round.press(team: 9, at: 1, arrived: 1, block: block)  // no such team
        XCTAssertNil(round.update(now: 2))
        XCTAssertNil(round.answer)
    }

    func testRightClosesUntilReset() throws {
        press(1, 1)
        _ = round.update(now: 1.1)
        let points = try XCTUnwrap(round.right())
        XCTAssertEqual(points.team, 1)
        XCTAssertEqual(points.points, 10)
        XCTAssertTrue(round.isClosed)
        XCTAssertNil(round.right(), "judged only once")
        press(2, 2)
        XCTAssertNil(round.update(now: 3), "after right only Reset opens it")
        round.reset()
        press(2, 4)
        XCTAssertEqual(round.update(now: 4.1), .first(team: 2))
    }

    func testWrongOpensForTheOthersAndLocksUntilReset() {
        press(1, 1)
        _ = round.update(now: 1.1)
        round.wrong(now: 2)
        XCTAssertNil(round.answer)
        XCTAssertFalse(round.isClosed)
        press(1, 3)
        XCTAssertNil(round.update(now: 4), "a wrong team stays locked")
        press(2, 5)
        XCTAssertEqual(round.update(now: 5.1), .first(team: 2))
    }

    func testEveryTeamWrongClosesTheRound() {
        for team in 1...4 {
            press(team, Double(team))
            _ = round.update(now: Double(team) + 0.1)
            round.wrong(now: Double(team) + 0.2)
        }
        XCTAssertTrue(round.isClosed)
        XCTAssertNil(round.winner)
        round.reset()
        XCTAssertFalse(round.isClosed)
        XCTAssertTrue(round.locks.isEmpty)
    }

    func testTimedLockEndsByItself() {
        press(1, 1, block: timed)
        _ = round.update(now: 1.1)
        round.wrong(now: 2)
        XCTAssertTrue(round.isLocked(1, at: 6.9))
        press(1, 6.9, block: timed)
        XCTAssertNil(round.update(now: 7), "pressed before the lock ended")
        press(1, 7.0, block: timed)
        XCTAssertEqual(round.update(now: 7.1), .first(team: 1))
    }

    func testTimeUpCountsAsWrong() throws {
        press(1, 1)
        _ = round.update(now: 1.1)
        XCTAssertEqual(try XCTUnwrap(round.answer).remaining(at: 6.1), 10, accuracy: 0.001)
        XCTAssertNil(round.update(now: 16.0))
        XCTAssertEqual(round.update(now: 16.1), .timeUp(team: 1))
        XCTAssertNil(round.answer)
        XCTAssertEqual(round.locks[1], .untilReset)
    }

    func testTimeAndPointsComeFromTheBlockAtThePress() throws {
        let other = Block(seconds: 60, points: 50, id: "b")
        press(1, 1, block: other)
        _ = round.update(now: 1.1)  // the host has moved on to a slide with another block meanwhile
        XCTAssertEqual(try XCTUnwrap(round.answer).deadline, 61.1, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(round.right()).points, 50)
    }

    func testResetAtAnyTime() {
        press(1, 1)
        round.reset()
        XCTAssertNil(round.update(now: 2), "a press being collected is dropped too")
        press(2, 3)
        _ = round.update(now: 3.1)
        round.reset()
        XCTAssertNil(round.answer)
    }

    func testLights() throws {
        let quiz = Slide(file: "q.pdf", page: 0, block: "a", id: "q")
        let next = Slide(file: "q.pdf", page: 1, block: "a", id: "n")
        let plain = Slide(file: "q.pdf", page: 2, id: "p")
        XCTAssertEqual(round.light(for: 1, at: 0, slide: quiz), .open)
        XCTAssertEqual(round.light(for: 1, at: 0, slide: plain), .passive)

        round.press(team: 1, at: 1, arrived: 1, block: timed)
        _ = round.update(now: 1.1)
        XCTAssertEqual(round.light(for: 1, at: 2, slide: quiz), .first(deadline: 16.1))
        XCTAssertEqual(round.light(for: 2, at: 2, slide: quiz), .otherFirst)
        round.wrong(now: 3)
        XCTAssertEqual(round.light(for: 1, at: 4, slide: quiz), .fading(until: 8))
        XCTAssertEqual(round.light(for: 1, at: 8, slide: quiz), .open, "white again once the lock is over")
        XCTAssertEqual(round.light(for: 2, at: 4, slide: quiz), .open)

        press(2, 5)
        _ = round.update(now: 5.1)
        round.wrong(now: 6)
        XCTAssertEqual(round.light(for: 2, at: 100, slide: quiz), .locked)

        press(3, 7)
        _ = round.update(now: 7.1)
        _ = try XCTUnwrap(round.right(on: quiz.id))
        XCTAssertEqual(round.light(for: 3, at: 8, slide: quiz), .first(deadline: nil))
        XCTAssertEqual(round.light(for: 4, at: 8, slide: quiz), .otherFirst)
        XCTAssertEqual(round.light(for: 3, at: 9, slide: next), .passive, "next slide: closed until Reset")
        XCTAssertEqual(round.light(for: 2, at: 9, slide: next), .locked)
        round.reset()
        XCTAssertEqual(round.light(for: 2, at: 9, slide: next), .open)
    }

    // MARK: Blocks and teams

    func testLockOfABlock() {
        var deck = Deck(slides: [Slide(file: "q.pdf", page: 0)])
        deck.add(Block(id: "a"), at: 0)
        XCTAssertNil(deck.block("a")?.lockSeconds, "until Reset, as before")
        deck.setLock("a", seconds: 0)
        XCTAssertEqual(deck.block("a")?.lockSeconds, 1)
        deck.setLock("a", seconds: 9999)
        XCTAssertEqual(deck.block("a")?.lockSeconds, 600)
        deck.setLock("a", seconds: nil)
        XCTAssertNil(deck.block("a")?.lockSeconds)
        XCTAssertEqual(deck.block(at: 0)?.id, "a")
        XCTAssertNil(deck.block(at: 1))
        XCTAssertNil(deck.block(at: nil))
        let broken = Deck(slides: [Slide(file: "q.pdf", block: "b")], blocks: [Block(lockSeconds: -3, id: "b")])
        XCTAssertEqual(broken.block("b")?.lockSeconds, 1)
    }

    func testShowsWithoutLockStillOpen() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try ShowStore(folder: folder)
        let json = """
        {"format": 2, "id": "abc", "title": "Quiz", "blocks": [{"id": "a", "seconds": 20, "points": 5}],
         "slides": [{"id": "x", "file": "/q.pdf", "page": 0, "block": "a"}]}
        """
        try Data(json.utf8).write(to: folder.appendingPathComponent("abc.json"))
        let show = try XCTUnwrap(store.loadAll().shows.first)
        XCTAssertEqual(show.blocks, [Block(seconds: 20, points: 5, id: "a")])
        var timed = show
        timed.blocks[0].lockSeconds = 8
        try store.save(timed)
        XCTAssertEqual(store.loadAll().shows.first?.blocks.first?.lockSeconds, 8)
    }

    func testTeamsAreAlwaysTen() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TeamStore(file: folder.appendingPathComponent("teams.json"))
        XCTAssertEqual(store.load().map(\.name), (1...10).map { "Team \($0)" })
        var teams = store.load()
        teams[2].name = "Die Füchse"
        teams[2].points = 30
        try store.save(Array(teams.prefix(5)) + [Team(number: 42)])
        let loaded = store.load()
        XCTAssertEqual(loaded.count, 10)
        XCTAssertEqual(loaded[2], Team(number: 3, name: "Die Füchse", points: 30))
        XCTAssertEqual(loaded[9], Team(number: 10))
        try Data("broken".utf8).write(to: store.file)
        XCTAssertEqual(store.load(), (1...10).map { Team(number: $0) })
    }
}
