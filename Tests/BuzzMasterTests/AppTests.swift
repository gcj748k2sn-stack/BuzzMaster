import AppKit
import BuzzMasterCore
import SwiftUI
import XCTest
@testable import BuzzMaster

/// Sends real mouse and key events to a real window.
/// With BUZZMASTER_PICTURES set to a folder, pictures of the window are kept there.
@MainActor
final class AppTests: XCTestCase {
    private var folder: URL!
    private var quiz: String { folder.appendingPathComponent("quiz.pdf").path }
    private var photo: String { folder.appendingPathComponent("photo.png").path }
    private var defaults: UserDefaults!
    private var model: AppModel!
    private var window: NSWindow!

    override func setUp() async throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let base = URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath()
        folder = base.appendingPathComponent("Übung \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: UUID().uuidString)
        makePDF(quiz, ["Welcome", "Which planet has the most moons?", "Answer: Saturn", "How many strings does a violin have?"])
        try makePhoto(photo, orientation: 1)
        try start()
    }

    override func tearDown() async throws {
        model?.stopLive()
        window?.close()
        window = nil
        model = nil
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: Step 1

    func testSwitchBetweenDevicesAndSlides() throws {
        XCTAssertNotNil(track)
        model.section = .devices
        wait()
        XCTAssertNil(track)
        try picture("devices")
        model.section = .slides
        wait()
        XCTAssertNotNil(track)
    }

    // MARK: Step 2

    func testReorderAndRestart() throws {
        try picture("empty")
        fill()
        XCTAssertEqual(pages, [0, 1, 2, 3])
        try drag(0, to: rect(2).maxX)
        XCTAssertEqual(pages, [1, 2, 0, 3])
        XCTAssertEqual(model.deck.current, 2)
        try drag(3, to: 5)
        XCTAssertEqual(pages, [3, 1, 2, 0])
        model.rename(to: "Quiz night")
        try restart()
        XCTAssertEqual(pages, [3, 1, 2, 0])
        XCTAssertEqual(model.show.title, "Quiz night")
        XCTAssertEqual(model.files, [photo, quiz])
        try picture("slides")
    }

    func testClickSelectsWithoutMoving() throws {
        fill()
        try drag(2, to: rect(2).midX + 20)
        XCTAssertEqual(pages, [0, 1, 2, 3])
        XCTAssertEqual(model.deck.current, 2)
        XCTAssertFalse(model.undoManager?.undoActionName == "Move Slide")
    }

    func testDropFilesBetweenSlides() throws {
        fill()
        let place = NSPoint(x: rect(1).maxX, y: rect(1).midY)
        let info = FakeDrag(files: [photo, quiz, "/notes.txt"], at: try XCTUnwrap(track).convert(place, to: nil))
        XCTAssertEqual(track?.draggingEntered(info), .copy)
        XCTAssertEqual(track?.dropGap, 2)
        try picture("drop")
        XCTAssertEqual(track?.performDragOperation(info), true)
        XCTAssertEqual(pages, [0, 1, nil, 0, 1, 2, 3, 2, 3])
        XCTAssertNil(track?.dropGap)
        let text = FakeDrag(files: ["/notes.txt"], at: .zero)
        XCTAssertEqual(track?.draggingEntered(text), [])
    }

    func testArrowKeys() throws {
        fill()
        press(123)
        XCTAssertEqual(model.deck.current, 0)
        for expected in [1, 2, 3, 3] {
            press(124)
            XCTAssertEqual(model.deck.current, expected)
        }
        model.previewChoice = .next
        XCTAssertNil(model.previewed)
        press(123)
        XCTAssertEqual(model.previewed?.page, 3)
    }

    func testArrowKeysStayInTheTitleWhileTyping() throws {
        fill()
        model.newShow()
        fill()
        wait()
        XCTAssertTrue(window.firstResponder is NSTextView, "the title should be ready for typing")
        press(124)
        XCTAssertEqual(model.deck.current, 0)
        window.makeFirstResponder(nil)
        press(124)
        XCTAssertEqual(model.deck.current, 1)
    }

    func testRemoveUndoRedo() throws {
        fill()
        try drag(1, to: rect(1).midX)  // a plain click
        let key = try keyEvent(51)
        track?.keyDown(with: key)
        XCTAssertEqual(pages, [0, 2, 3])
        let undo = try XCTUnwrap(model.undoManager)
        undo.undo()
        XCTAssertEqual(pages, [0, 1, 2, 3])
        undo.redo()
        XCTAssertEqual(pages, [0, 2, 3])
        try restart()
        XCTAssertEqual(pages, [0, 2, 3])
        for _ in 0..<5 { track?.keyDown(with: key) }
        XCTAssertEqual(pages, [])
        XCTAssertNil(model.deck.current)
    }

    func testShowsAreKeptApart() throws {
        fill()
        model.rename(to: "Quiz night")
        let quizShow = model.show.id
        model.newShow()
        XCTAssertEqual(pages, [])
        model.rename(to: "  ")
        XCTAssertEqual(model.show.title, Show.newTitle)
        model.rename(to: "A party")
        XCTAssertEqual(model.shows.map(\.title), ["A party", "Quiz night"])
        model.open(quizShow)
        XCTAssertEqual(pages, [0, 1, 2, 3])
        try restart()
        XCTAssertEqual(model.show.id, quizShow)
        XCTAssertEqual(model.shows.count, 2)
    }

    func testMissingAndDamagedFiles() throws {
        fill()
        let broken = folder.appendingPathComponent("broken.pdf").path
        try Data("no pdf".utf8).write(to: URL(fileURLWithPath: broken))
        model.add([broken], at: 0)
        XCTAssertEqual(model.message?.text, "Cannot read broken.pdf")
        model.message = nil
        XCTAssertEqual(pages, [0, 1, 2, 3])
        try FileManager.default.removeItem(atPath: quiz)
        wait(0.8)
        XCTAssertEqual(model.files, [broken, photo])
        model.select(1)
        wait()
        try picture("missing")
        XCTAssertEqual(problem(quiz, 1), "File not found: quiz.pdf")
        XCTAssertEqual(problem(broken, 0), "Cannot read broken.pdf")
    }

    func testPagesAndPhotosAreDrawnTheRightWayUp() throws {
        let page = try XCTUnwrap(image(quiz, 1))
        XCTAssertEqual([page.width, page.height], [800, 450])
        XCTAssertEqual(color(page, x: 10, y: 10), [233, 119, 110])  // top: red
        XCTAssertEqual(color(page, x: 10, y: 440), [39, 50, 74])  // bottom: dark bar
        let flat = try XCTUnwrap(image(photo, nil))
        XCTAssertEqual([flat.width, flat.height], [400, 200])  // never enlarged
        XCTAssertEqual(color(flat, x: 5, y: 5), [255, 0, 0])
        let turned = folder.appendingPathComponent("turned.jpg").path
        try makePhoto(turned, orientation: 6)
        let upright = try XCTUnwrap(image(turned, nil))
        XCTAssertEqual([upright.width, upright.height], [200, 400])
    }

    func testLongShowScrollsAndLoadsOnlyWhatIsVisible() throws {
        let long = folder.appendingPathComponent("long.pdf").path
        makePDF(long, (0..<150).map(String.init))
        model.link(folder: folder.path)
        model.add([long], at: 0)
        wait(0.6)
        XCTAssertLessThan(model.thumbs.version, 25)
        model.select(149)
        wait()
        let scroll = try XCTUnwrap(track?.enclosingScrollView as? TimelineScroll)
        let visible = scroll.contentView.bounds
        XCTAssertTrue(visible.contains(NSPoint(x: rect(149).midX, y: rect(149).midY)), "\(visible)")
        scroll.scroll(by: -100_000)
        XCTAssertEqual(scroll.contentView.bounds.minX, 0)
    }

    // MARK: Step 3

    func testBlocksFromPanelToRestart() throws {
        fill()
        model.panelTab = .blocks
        wait()
        let track = try XCTUnwrap(track)
        let info = FakeDrag(block: track.convert(NSPoint(x: rect(1).midX, y: 60), to: nil))
        XCTAssertEqual(track.draggingEntered(info), .copy)
        XCTAssertEqual(track.dropSlide, 1)
        XCTAssertNil(track.dropGap)
        try picture("block-drop")
        XCTAssertTrue(track.performDragOperation(info))
        XCTAssertEqual(blocks, [nil, 0, nil, nil])
        XCTAssertEqual(track.draggingEntered(info), [], "this slide already has a block")
        track.draggingExited(nil)

        try dragBar(0, from: .maxXEdge, to: rect(2).midX)
        XCTAssertEqual(blocks, [nil, 0, 0, nil])
        try dragBar(0, from: nil, to: bar(0).midX + TrackLayout.step)
        XCTAssertEqual(blocks, [nil, nil, 0, 0])
        try dragBar(0, from: .minXEdge, to: rect(3).midX)
        XCTAssertEqual(blocks, [nil, nil, nil, 0])
        try dragBar(0, from: .minXEdge, to: rect(1).midX)
        XCTAssertEqual(blocks, [nil, 0, 0, 0])

        model.addBlock(at: 0)
        let first = try XCTUnwrap(model.selectedBlock)
        model.setBlock(first.id, seconds: 20, points: 25)
        wait()
        try picture("blocks")
        try restart()
        XCTAssertEqual(blocks, [1, 0, 0, 0])
        XCTAssertEqual(model.deck.block(first.id), Block(seconds: 20, points: 25, id: first.id))
        XCTAssertNil(model.selectedBlock)
    }

    func testClickAndDeleteBlock() throws {
        fill()
        model.addBlock(at: 2)
        model.select(0)
        XCTAssertNil(model.selectedBlock)
        model.panelTab = .sources
        try dragBar(0, from: nil, to: bar(0).midX)  // a plain click
        XCTAssertNotNil(model.selectedBlock)
        XCTAssertEqual(model.panelTab, .blocks)
        XCTAssertEqual(model.deck.current, 0)
        let key = try keyEvent(51)
        track?.keyDown(with: key)
        XCTAssertEqual(blocks, [nil, nil, nil, nil])
        XCTAssertEqual(pages, [0, 1, 2, 3], "only the block is removed")
        model.undoManager?.undo()
        XCTAssertEqual(blocks, [nil, nil, 0, nil])
        model.select(0)
        track?.keyDown(with: key)
        XCTAssertEqual(pages, [1, 2, 3])
        XCTAssertEqual(blocks, [nil, 0, nil])
    }

    func testTypingANumberChangesOnlyThatBlock() throws {
        fill()
        model.addBlock(at: 0)
        let first = try XCTUnwrap(model.selectedBlockID)
        model.addBlock(at: 1)
        let second = try XCTUnwrap(model.selectedBlockID)
        model.selectBlock(first)
        wait()
        let fields = all(NSTextField.self, in: try XCTUnwrap(window.contentView)).filter { $0.isEditable && $0.stringValue == "15" }
        let field = try XCTUnwrap(fields.first)
        window.makeFirstResponder(field)
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.selectAll(nil)
        for digit in ["4", "2"] {
            editor.insertText(digit, replacementRange: editor.selectedRange())
            wait(0.1)
        }
        window.makeFirstResponder(nil)  // what a click elsewhere does
        wait()
        model.selectBlock(second)
        wait()
        XCTAssertEqual(model.deck.block(first)?.seconds, 42)
        XCTAssertEqual(model.deck.block(second)?.seconds, 15)
        model.undoManager?.undo()
        XCTAssertEqual(model.deck.block(first)?.seconds, 15, "typing is undone in one step")
    }

    // MARK: Steps 4 and 5

    func testLockSettingOfABlock() throws {
        fill()
        model.addBlock(at: 1)
        wait()  // otherwise undo takes back the block as well
        let id = try XCTUnwrap(model.selectedBlockID)
        XCTAssertNil(model.deck.block(id)?.lockSeconds, "until Reset unless changed")
        model.setLock(id, seconds: Block.lockSuggested)
        wait()
        try picture("block-lock")
        XCTAssertEqual(model.deck.block(id)?.lockSeconds, 5)
        model.undoManager?.undo()
        XCTAssertNil(model.deck.block(id)?.lockSeconds)
        model.setLock(id, seconds: 12)
        try restart()
        XCTAssertEqual(model.deck.block(id)?.lockSeconds, 12)
    }

    func testLiveRoundWithKeys() throws {
        fill()
        model.addBlock(at: 1)
        model.select(0)
        press(18)
        XCTAssertNil(model.round.answer, "buzzer keys work only live")

        model.setPoints(1, 77)
        model.startLive()
        wait()
        XCTAssertTrue(model.isLive)
        XCTAssertEqual(model.teams.map(\.points), Array(repeating: 0, count: 10), "a new show starts at 0")
        XCTAssertNotNil(beamer, "the beamer window is open")
        XCTAssertFalse(beamer?.canBecomeKey ?? true, "the beamer never takes the keyboard")
        try picture("live")

        press(18)
        wait(0.15)
        XCTAssertNil(model.round.answer, "slide 1 has no block")
        press(124)
        XCTAssertEqual(model.deck.current, 1)
        press(20)  // key 3
        press(18)  // key 1, a moment later
        wait(0.15)
        XCTAssertEqual(model.round.answer?.team, 3)
        try picture("live-first")
        let beamerView = try XCTUnwrap(beamer?.contentView)
        try save(beamerView, "beamer")

        model.judgeWrong()
        press(20)
        wait(0.15)
        XCTAssertNil(model.round.answer, "a wrong team is locked until Reset")
        press(29)  // key 0 is team 10
        wait(0.15)
        XCTAssertEqual(model.round.answer?.team, 10)
        model.judgeRight()
        XCTAssertEqual(model.team(10)?.points, 10)
        XCTAssertTrue(model.round.isClosed)
        press(19)
        wait(0.15)
        XCTAssertNil(model.round.answer, "after right only Reset opens the buzzers")
        wait()
        try picture("live-right")
        model.resetRound()
        XCTAssertEqual(model.team(10)?.points, 10, "Reset keeps the points")

        model.setPoints(2, 35)
        model.stopLive()
        XCTAssertFalse(model.isLive)
        XCTAssertNil(beamer)
        try restart()
        XCTAssertEqual(model.team(2)?.points, 35, "points survive a crash")
    }

    func testNothingCanBeEditedWhileLive() throws {
        fill()
        model.addBlock(at: 0)
        let id = try XCTUnwrap(model.selectedBlockID)
        let title = model.show.title
        model.startLive()
        wait()
        XCTAssertNil(model.selectedBlock)
        try drag(1, to: rect(3).maxX)
        XCTAssertEqual(pages, [0, 1, 2, 3])
        XCTAssertEqual(model.deck.current, 1, "a click still picks the slide")
        track?.keyDown(with: try keyEvent(51))
        model.remove(0)
        model.setBlock(id, seconds: 99)
        model.rename(to: "Other")
        model.newShow()
        XCTAssertEqual(pages, [0, 1, 2, 3])
        XCTAssertEqual(model.deck.block(id)?.seconds, 15)
        XCTAssertEqual(model.show.title, title)
        XCTAssertEqual(model.shows.count, 1)
        let info = FakeDrag(files: [photo], at: .zero)
        XCTAssertEqual(track?.draggingEntered(info), [])
        model.undoManager?.undo()
        XCTAssertEqual(pages, [0, 1, 2, 3], "nothing to undo while live")
        XCTAssertEqual(model.deck.blocks.count, 1)
        model.stopLive()
        model.remove(0)
        XCTAssertEqual(pages, [1, 2, 3])
    }

    func testTimeUpCountsAsWrong() throws {
        final class Clock { var now: TimeInterval = 1000 }
        let clock = Clock()
        model.clock = { clock.now }
        fill()
        model.addBlock(at: 0)
        let id = try XCTUnwrap(model.selectedBlockID)
        model.setLock(id, seconds: 5)
        model.startLive()
        /// Moves the clock on and lets the model look at it, as its timer does.
        func later(_ seconds: TimeInterval) {
            clock.now += seconds
            model.tick()
        }
        press(18)
        later(0.05)
        XCTAssertEqual(model.round.answer?.team, 1)
        later(14.9)
        XCTAssertEqual(model.round.answer?.team, 1)
        later(0.1)
        XCTAssertNil(model.round.answer, "time is up")
        press(18)
        later(0.05)
        XCTAssertNil(model.round.answer, "locked for 5 seconds")
        later(5)
        press(18)
        later(0.05)
        XCTAssertEqual(model.round.answer?.team, 1, "the lock is over")
        press(19)
        later(0.05)
        XCTAssertEqual(model.round.answer?.team, 1, "the others wait")
        wait()
        try picture("live-countdown")
    }

    func testClosingTheWindowStopsLive() throws {
        fill()
        model.startLive()
        wait()
        XCTAssertNotNil(beamer)
        window.close()
        wait()
        XCTAssertFalse(model.isLive)
        XCTAssertNil(beamer)
    }

    func testBrightness() throws {
        XCTAssertEqual(model.brightness, 60)
        model.brightness = 500
        XCTAssertEqual(model.brightness, 100)
        model.brightness = 35
        model.section = .devices
        try picture("devices-brightness")
        try restart()
        XCTAssertEqual(model.brightness, 35)
    }

    func testLogo() throws {
        let view = NSHostingView(rootView: LogoMark().frame(width: 300, height: 300).padding(20).background(Color.white))
        view.frame = NSRect(x: 0, y: 0, width: 340, height: 340)
        try save(view, "logo")
    }

    // MARK: Helpers

    private func start() throws {
        model = try AppModel(data: folder.appendingPathComponent("data"), defaults: defaults)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 780),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(model: model))
        window.setContentSize(NSSize(width: 1200, height: 780))
        window.makeKeyAndOrderFront(nil)
        wait()
    }

    private func restart() throws {
        window.close()
        try start()
    }

    private func fill() {
        model.link(folder: folder.path)
        model.add([quiz], at: 0)
        wait()
    }

    private func wait(_ seconds: Double = 0.3) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    private var pages: [Int?] { model.deck.slides.map(\.page) }
    private func rect(_ index: Int) -> CGRect { TrackLayout(count: pages.count).rect(of: index) }

    private var track: TrackView? { window.contentView.flatMap { find(TrackView.self, in: $0) } }
    private var beamer: BeamerWindow? { NSApp.windows.first { $0 is BeamerWindow && $0.isVisible } as? BeamerWindow }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let found = view as? T { return found }
        for child in view.subviews {
            if let found = find(type, in: child) { return found }
        }
        return nil
    }

    private func all<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        ([view as? T].compactMap { $0 }) + view.subviews.flatMap { all(type, in: $0) }
    }

    /// For every slide the number of its block, in the order they were added.
    private var blocks: [Int?] {
        model.deck.slides.map { slide in model.deck.blocks.firstIndex { $0.id == slide.block } }
    }

    private func bar(_ block: Int) -> CGRect {
        TrackLayout(count: pages.count).bar(model.deck.range(of: model.deck.blocks[block].id)!)
    }

    /// Takes a bar at one end (or in the middle) and lets go at x.
    private func dragBar(_ block: Int, from edge: CGRectEdge?, to x: CGFloat) throws {
        let track = try XCTUnwrap(track), bar = bar(block)
        let from = edge == .minXEdge ? bar.minX + 3 : edge == .maxXEdge ? bar.maxX - 3 : bar.midX
        func event(_ type: NSEvent.EventType, _ x: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: track.convert(NSPoint(x: x, y: bar.midY), to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        track.mouseDown(with: try event(.leftMouseDown, from))
        if x != from { track.mouseDragged(with: try event(.leftMouseDragged, x)) }
        track.mouseUp(with: try event(.leftMouseUp, x))
        wait(0.1)
    }

    private func drag(_ source: Int, to x: CGFloat) throws {
        let track = try XCTUnwrap(track)
        let y = rect(source).midY, from = rect(source).midX
        func event(_ type: NSEvent.EventType, _ x: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: track.convert(NSPoint(x: x, y: y), to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        track.mouseDown(with: try event(.leftMouseDown, from))
        if x != from {
            track.mouseDragged(with: try event(.leftMouseDragged, (from + x) / 2))
            track.mouseDragged(with: try event(.leftMouseDragged, x))
            if source == 0 { try picture("drag") }
        }
        track.mouseUp(with: try event(.leftMouseUp, x))
        wait(0.1)
    }

    private func keyEvent(_ code: UInt16) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.numericPad, .function],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: code
        ))
    }

    private func press(_ code: UInt16) {
        guard let event = try? keyEvent(code),
              let events = window.contentView.flatMap({ find(WindowEvents.EventView.self, in: $0) })
        else { return XCTFail("no window for keys") }
        _ = events.handle(event)
    }

    private func render(_ path: String, _ page: Int?) -> SlidePicture? {
        for _ in 0..<40 {
            if let picture = model.large.picture(path, page: page, size: CGSize(width: 800, height: 800)) { return picture }
            wait(0.05)
        }
        return nil
    }

    private func image(_ path: String, _ page: Int?) -> CGImage? {
        if case .image(let image) = render(path, page) { return image }
        return nil
    }

    private func problem(_ path: String, _ page: Int?) -> String? {
        if case .problem(let text) = render(path, page) { return text }
        return nil
    }

    /// Red, green and blue at a place counted from the top left.
    private func color(_ image: CGImage, x: Int, y: Int) -> [Int] {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return pixel.prefix(3).map(Int.init)
    }

    private func picture(_ name: String) throws {
        wait()
        try save(try XCTUnwrap(window.contentView), name)
    }

    private func save(_ view: NSView, _ name: String) throws {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let target = ProcessInfo.processInfo.environment["BUZZMASTER_PICTURES"] else { return }
        try FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: target).appendingPathComponent(name + ".png"))
    }

    /// Red pages with a dark bar at the bottom.
    private func makePDF(_ path: String, _ texts: [String]) {
        var box = CGRect(x: 0, y: 0, width: 960, height: 540)
        let pdf = CGContext(URL(fileURLWithPath: path) as CFURL, mediaBox: &box, nil)!
        func fill(_ hex: UInt32, _ area: CGRect) {
            pdf.setFillColor(NSColor(hex: hex).cgColor)
            pdf.fill(area)
        }
        for text in texts {
            pdf.beginPDFPage(nil)
            fill(0xE9776E, box)
            fill(0x27324A, CGRect(x: 0, y: 0, width: 960, height: 60))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: pdf, flipped: false)
            (text as NSString).draw(
                in: NSRect(x: 80, y: 160, width: 800, height: 200),
                withAttributes: [.font: NSFont.boldSystemFont(ofSize: 64), .foregroundColor: NSColor.white]
            )
            NSGraphicsContext.restoreGraphicsState()
            pdf.endPDFPage()
        }
        pdf.closePDF()
    }

    private func makePhoto(_ path: String, orientation: Int) throws {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        let type = path.hasSuffix("png") ? "public.png" : "public.jpeg"
        let file = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, type as CFString, 1, nil))
        let info = [kCGImagePropertyOrientation: orientation] as CFDictionary
        CGImageDestinationAddImage(file, try XCTUnwrap(context.makeImage()), info)
        XCTAssertTrue(CGImageDestinationFinalize(file))
    }
}

/// Stands in for files that are being dragged over the timeline.
private final class FakeDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard(name: .init(UUID().uuidString))
    let draggingLocation: NSPoint

    init(files: [String], at place: NSPoint) {
        draggingLocation = place
        super.init()
        draggingPasteboard.clearContents()
        draggingPasteboard.writeObjects(files.map { URL(fileURLWithPath: $0) as NSURL })
    }

    init(block place: NSPoint) {
        draggingLocation = place
        super.init()
        draggingPasteboard.clearContents()
        draggingPasteboard.setString("new", forType: .buzzBlock)
    }

    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .copy }
    var draggedImageLocation: NSPoint { .zero }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
