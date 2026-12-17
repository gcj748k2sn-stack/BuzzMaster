#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import BuzzMasterCore

final class CoreTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Übung \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func slides(_ count: Int) -> [Slide] { (0..<count).map { Slide(file: "quiz.pdf", page: $0) } }
    private func pages(_ deck: Deck) -> [Int?] { deck.slides.map(\.page) }

    func testMoveIntoEveryGap() {
        for source in 0..<4 {
            for gap in 0...4 {
                var expected: [Int?] = [0, 1, 2, 3]
                expected[source] = nil
                expected.insert(source, at: gap)
                expected.removeAll { $0 == nil }
                var deck = Deck(slides: slides(4))
                let moved = deck.move(source, toGap: gap)
                XCTAssertEqual(pages(deck), expected)
                XCTAssertEqual(moved, expected != [0, 1, 2, 3])
                if moved { XCTAssertEqual(deck.slides[deck.current!].page, source) }
            }
        }
    }

    func testStepStopsAtBothEnds() {
        var deck = Deck(slides: slides(3))
        deck.step(-1)
        XCTAssertEqual(deck.current, 0)
        XCTAssertFalse(deck.hasPrevious)
        for expected in [1, 2, 2] {
            deck.step(1)
            XCTAssertEqual(deck.current, expected)
        }
        XCTAssertFalse(deck.hasNext)
    }

    func testInsertAndRemove() {
        var deck = Deck()
        XCTAssertNil(deck.current)
        deck.step(1)
        XCTAssertFalse(deck.hasNext)
        deck.insert(slides(3), at: 0)
        deck.insert([Slide(file: "photo.png")], at: 2)
        XCTAssertEqual(pages(deck), [0, 1, nil, 2])
        XCTAssertEqual(deck.current, 2)
        deck.remove(3)
        XCTAssertEqual(deck.current, 2)
        for _ in 0..<5 { deck.remove(0) }
        XCTAssertEqual(deck, Deck())
    }

    func testSavingKeepsEverything() throws {
        let store = try ShowStore(folder: folder.appendingPathComponent("shows"))
        let show = Show(title: "Köln “Quiz”", folder: "/Users/me/Übung", slides: slides(2) + [Slide(file: "a/b.png")])
        try store.save(show)
        try store.save(show)
        XCTAssertEqual(store.loadAll().shows, [show])
        XCTAssertEqual(store.loadAll().problems, [])
    }

    func testReadsShowsOfThePythonVersion() throws {
        let store = try ShowStore(folder: folder)
        let json = """
        {"format": 1, "id": "abc", "title": "Quiz", "folder": null,
         "slides": [{"id": "x", "file": "/q.pdf", "page": 0}, {"id": "y", "file": "/p.png", "page": null}]}
        """
        try Data(json.utf8).write(to: folder.appendingPathComponent("abc.json"))
        let show = try XCTUnwrap(store.loadAll().shows.first)
        XCTAssertEqual(show.slides.map(\.page), [0, nil])
        XCTAssertNil(show.folder)
    }

    func testDamagedFilesAreReportedAndLeftAlone() throws {
        let store = try ShowStore(folder: folder)
        try store.save(Show())
        let bad = folder.appendingPathComponent("bad.json")
        let good = #"{"format":1,"id":"other","title":"","slides":[]}"#
        for text in ["{ half", "[]", "{}", #"{"format": 99}"#, "null", "", good] {
            try Data(text.utf8).write(to: bad)
            let (shows, problems) = store.loadAll()
            XCTAssertEqual(shows.count, 1, text)
            XCTAssertEqual(problems.count, 1, text)
            XCTAssertEqual(try String(contentsOf: bad, encoding: .utf8), text)
        }
    }

    func testMovedFolderAndOtherFolder() {
        var show = Show(folder: "/old", slides: slides(1))
        show.link(folder: "/moved") { $0 == "/moved/quiz.pdf" }
        XCTAssertEqual(show.path(of: show.slides[0]), "/moved/quiz.pdf")
        XCTAssertEqual(show.slides[0].file, "quiz.pdf")
        show.link(folder: "/other") { _ in false }
        XCTAssertEqual(show.slides[0].file, "/moved/quiz.pdf")
        show.link(folder: "/moved") { _ in false }
        XCTAssertEqual(show.slides[0].file, "quiz.pdf")
        show.link(folder: "/mov") { _ in false }  // a name that only starts the same
        XCTAssertEqual(show.slides[0].file, "/moved/quiz.pdf")
    }

    func testTimelinePlaces() {
        let layout = TrackLayout(count: 4)
        for index in 0..<4 {
            let area = layout.rect(of: index)
            XCTAssertEqual(layout.slide(at: CGPoint(x: area.midX, y: area.midY)), index)
            XCTAssertEqual(layout.gap(at: area.minX + 1), index)
            XCTAssertEqual(layout.gap(at: area.maxX - 1), index + 1)
        }
        XCTAssertNil(layout.slide(at: CGPoint(x: layout.x(ofGap: 2), y: 50)))
        XCTAssertNil(layout.slide(at: CGPoint(x: 5, y: 50)))
        XCTAssertEqual(layout.gap(at: -500), 0)
        XCTAssertEqual(layout.gap(at: 5000), 4)
        XCTAssertEqual(TrackLayout(count: 0).gap(at: 300), 0)
    }

    // MARK: Blocks

    /// Letters for blocks, dots for slides without: "aa.b"
    private func deck(_ text: String) -> Deck {
        let names = text.map { $0 == "." ? nil : String($0) }
        return Deck(
            slides: names.enumerated().map { Slide(file: "quiz.pdf", page: $0.offset, block: $0.element) },
            blocks: Set(names.compactMap { $0 }).sorted().map { Block(id: $0) }
        )
    }

    private func text(_ deck: Deck) -> String { deck.slides.map { $0.block ?? "." }.joined() }

    func testMovingSlidesKeepsBlocksTogether() {
        func move(_ text_: String, _ source: Int, _ gap: Int) -> String {
            var result = deck(text_)
            result.move(source, toGap: gap)
            XCTAssertEqual(result, Deck(slides: result.slides, blocks: result.blocks, current: result.current))
            XCTAssertEqual(Set(result.blocks.map(\.id)), Set(result.slides.compactMap(\.block)))
            return text(result)
        }
        XCTAssertEqual(move("a...", 0, 4), "...a")  // its own block moves along
        XCTAssertEqual(move("aa..", 0, 4), "a...")  // leaves the block
        XCTAssertEqual(move("aa..", 0, 2), "aa..")  // stays next to it
        XCTAssertEqual(move("aa..", 3, 1), "aaa.")  // joins in the middle
        XCTAssertEqual(move("aa..", 3, 0), ".aa.")  // does not join at the edge
        XCTAssertEqual(move("aab.", 2, 1), "aaa.")  // a single block dissolves in another
        XCTAssertEqual(move("aabb", 0, 3), "abbb")
        XCTAssertEqual(move("aabb", 0, 4), "abb.")
    }

    func testAnyMoveKeepsTheRules() {
        for start in ["aabb..", "a.bbb.", ".aaaa.", "abcdef", "......"] {
            for source in 0..<6 {
                for gap in 0...6 {
                    var result = deck(start)
                    result.move(source, toGap: gap)
                    XCTAssertEqual(result.slides.count, 6)
                    for block in result.blocks {
                        let range = result.range(of: block.id)!
                        XCTAssertTrue(result.slides[range].allSatisfy { $0.block == block.id }, "\(start) \(source) \(gap)")
                    }
                }
            }
        }
    }

    func testInsertAndRemoveWithBlocks() {
        var inside = deck("aa.")
        inside.insert(slides(2), at: 1)
        XCTAssertEqual(text(inside), "aaaa.")
        var edge = deck("aa.")
        edge.insert(slides(1), at: 2)
        XCTAssertEqual(text(edge), "aa..")
        var gone = deck("ab.")
        gone.remove(0)
        XCTAssertEqual(text(gone), "b.")
        XCTAssertEqual(gone.blocks.map(\.id), ["b"])
    }

    func testStretchAndShiftStopAtNeighbors() {
        let start = deck("a..bb.c")
        XCTAssertEqual(start.stretched("a", lastTo: 6), 0...2)
        XCTAssertEqual(start.stretched("a", lastTo: -3), 0...0)
        XCTAssertEqual(start.stretched("b", firstTo: 0), 1...4)
        XCTAssertEqual(start.stretched("b", firstTo: 9), 4...4)
        XCTAssertEqual(start.stretched("b", lastTo: 9), 3...5)
        XCTAssertEqual(start.shifted("b", by: 9), 4...5)
        XCTAssertEqual(start.shifted("b", by: -9), 1...2)
        XCTAssertEqual(start.shifted("c", by: 1), 6...6)
        XCTAssertNil(start.shifted("x", by: 1))
        var moved = start
        moved.place("b", on: 1...2)
        XCTAssertEqual(text(moved), "abb...c")
        moved.place("b", on: 0...1)  // taken by a
        XCTAssertEqual(text(moved), "abb...c")
    }

    func testAddSetAndRemoveBlock() {
        var deck = Deck(slides: slides(2))
        deck.add(Block(id: "a"), at: 1)
        deck.add(Block(id: "b"), at: 1)  // already has one
        deck.add(Block(id: "c"), at: 7)
        XCTAssertEqual(deck.blocks, [Block(seconds: 15, points: 10, id: "a")])
        deck.set("a", seconds: 0, points: 5000)
        XCTAssertEqual(deck.block("a"), Block(seconds: 1, points: 1000, id: "a"))
        deck.set("a", seconds: 30)
        XCTAssertEqual(deck.block("a"), Block(seconds: 30, points: 1000, id: "a"))
        deck.removeBlock("a")
        XCTAssertFalse(deck.differs(from: Deck(slides: deck.slides)))
        XCTAssertEqual(text(deck), "..")
    }

    func testRepairsBrokenBlocks() {
        let broken = Deck(
            slides: ["a", nil, "a", "x", "b"].map { Slide(file: "q.pdf", block: $0) },
            blocks: [Block(id: "a"), Block(seconds: -5, id: "b"), Block(id: "a"), Block(id: "unused")]
        )
        XCTAssertEqual(text(broken), "a...b")
        XCTAssertEqual(broken.blocks.map(\.id), ["a", "b"])
        XCTAssertEqual(broken.block("b")?.seconds, 1)
    }

    func testBlocksAreSaved() throws {
        let store = try ShowStore(folder: folder)
        let deck = deck("aa.b")
        let show = Show(slides: deck.slides, blocks: deck.blocks)
        try store.save(show)
        XCTAssertEqual(store.loadAll().shows, [show])
    }

    func testColumnsAndBars() {
        let layout = TrackLayout(count: 3)
        XCTAssertEqual(layout.column(at: -50), 0)
        XCTAssertEqual(layout.column(at: layout.rect(of: 1).minX + 1), 1)
        XCTAssertEqual(layout.column(at: layout.rect(of: 1).maxX - 1), 1)
        XCTAssertEqual(layout.column(at: 9999), 2)
        XCTAssertNil(TrackLayout(count: 0).column(at: 20))
        XCTAssertEqual(layout.bar(1...2).minX, layout.rect(of: 1).minX)
        XCTAssertEqual(layout.bar(1...2).maxX, layout.rect(of: 2).maxX)
        XCTAssertNil(layout.slide(at: CGPoint(x: layout.bar(1...1).midX, y: layout.bar(1...1).midY)))
    }
}
