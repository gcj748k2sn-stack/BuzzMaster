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
}
