import AppKit
import BuzzMasterCore
import SwiftUI

/// The slides in a row, reordered by drag and drop.
struct Timeline: NSViewRepresentable {
    @ObservedObject var model: AppModel
    @ObservedObject var renderer: Renderer

    func makeNSView(context: Context) -> TimelineScroll {
        TimelineScroll(track: TrackView(model: model, renderer: renderer))
    }

    func updateNSView(_ view: TimelineScroll, context: Context) {
        view.track.refresh()
    }
}

/// Scrolls sideways, also with a plain mouse wheel and while dragging near the border.
final class TimelineScroll: NSScrollView {
    let track: TrackView

    init(track: TrackView) {
        self.track = track
        super.init(frame: .zero)
        drawsBackground = false
        hasHorizontalScroller = true
        autohidesScrollers = true
        documentView = track
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func tile() {
        super.tile()
        track.fit()
    }

    override func scrollWheel(with event: NSEvent) {
        if event.scrollingDeltaX == 0, event.scrollingDeltaY != 0 {
            let speed: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
            scroll(by: -event.scrollingDeltaY * speed)
        } else {
            super.scrollWheel(with: event)
        }
    }

    func scroll(by amount: CGFloat) {
        let end = max(track.frame.width - contentView.bounds.width, 0)
        let x = min(max(contentView.bounds.minX + amount, 0), end)
        contentView.scroll(to: NSPoint(x: x, y: contentView.bounds.minY))
        reflectScrolledClipView(contentView)
    }
}

/// Draws the slides and handles the mouse.
final class TrackView: NSView {
    private let model: AppModel
    private let renderer: Renderer

    /// What is being dragged in from outside.
    private enum Incoming { case files, block }
    /// Which part of a block's bar the mouse holds.
    private enum Grip { case first, last, whole }

    private var incoming: Incoming?
    private(set) var dropSlide: Int?  // the slide that would get a new block
    private var held: (id: Block.ID, grip: Grip)?
    private(set) var heldRange: ClosedRange<Int>?  // where the held block would end up
    private var pressed: Int?
    private var pressedAt = NSPoint.zero
    private var ghostAt: NSPoint?  // mouse place while a slide is being dragged
    private(set) var dropGap: Int?  // where a drop would land
    private var shownCurrent: Int?
    private var shownShow = ""
    private var scrollTimer: Timer?
    private var mouse = NSPoint.zero  // during a drag, counted in the window

    private var deck: Deck { model.deck }
    private var layout_: TrackLayout { TrackLayout(count: model.deck.slides.count) }

    init(model: AppModel, renderer: Renderer) {
        self.model = model
        self.renderer = renderer
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL, .buzzBlock])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Keeping up with the model

    func refresh() {
        if let pressed, !deck.slides.indices.contains(pressed) { endDrag() }
        if model.isLive, pressed != nil || held != nil { endDrag() }
        if let held, deck.block(held.id) == nil { endDrag() }
        window?.invalidateCursorRects(for: self)
        fit()
        updateToolTips()
        if shownCurrent != deck.current || shownShow != model.show.id {
            shownCurrent = deck.current
            shownShow = model.show.id
            if let current = deck.current, ghostAt == nil {
                scrollToVisible(layout_.rect(of: current).insetBy(dx: -30, dy: 0))
            }
        }
        needsDisplay = true
    }

    /// As wide as the slides need, and at least as large as the visible part.
    func fit() {
        guard let visible = enclosingScrollView?.contentView.bounds.size else { return }
        let size = NSSize(width: max(layout_.width, visible.width), height: visible.height)
        if frame.size != size { setFrameSize(size) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        dirtyRect.fill()
        guard !deck.slides.isEmpty else {
            drawEmpty()
            return
        }
        for index in deck.slides.indices {
            let area = layout_.rect(of: index)
            let whole = area.insetBy(dx: -8, dy: -8).union(area.offsetBy(dx: 0, dy: TrackLayout.labelHeight))
            guard whole.intersects(dirtyRect) else { continue }  // off screen: do not even load it
            drawPicture(index, in: area, opacity: ghostAt != nil && index == pressed ? 0.3 : 1)
            drawFrame(index, around: area)
        }
        drawBlocks()
        if let dropGap {
            Palette.red.setStroke()
            let line = NSBezierPath()
            line.lineWidth = 4
            line.lineCapStyle = .round
            line.move(to: NSPoint(x: layout_.x(ofGap: dropGap), y: TrackLayout.top - 4))
            line.line(to: NSPoint(x: layout_.x(ofGap: dropGap), y: TrackLayout.top + TrackLayout.thumb.height + 4))
            line.stroke()
        }
        if let ghostAt, let pressed {
            let move = NSPoint(x: ghostAt.x - pressedAt.x, y: ghostAt.y - pressedAt.y)
            drawPicture(pressed, in: layout_.rect(of: pressed).offsetBy(dx: move.x, dy: move.y), opacity: 0.85)
        }
    }

    private func drawBlocks() {
        for block in deck.blocks {
            guard let range = held?.id == block.id ? heldRange ?? deck.range(of: block.id) : deck.range(of: block.id)
            else { continue }
            let selected = block.id == model.selectedBlockID
            let bar = layout_.bar(range)
            let shape = NSBezierPath(roundedRect: bar.insetBy(dx: 0.75, dy: 0.75), xRadius: 7, yRadius: 7)
            (selected ? Palette.red : Palette.redSoft).setFill()
            shape.fill()
            shape.lineWidth = 1.5
            Palette.red.setStroke()
            shape.stroke()
            write(
                "\(block.seconds) s · \(block.points) pts", in: bar.insetBy(dx: 8, dy: 0),
                size: 12.5, bold: true, color: selected ? Palette.onRed : Palette.ink
            )
        }
        if let dropSlide {
            let shape = NSBezierPath(roundedRect: layout_.bar(dropSlide...dropSlide).insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
            shape.lineWidth = 2
            shape.setLineDash([5, 4], count: 2, phase: 0)
            Palette.red.setStroke()
            shape.stroke()
        }
    }

    private func drawEmpty() {
        let area = NSRect(
            x: TrackLayout.left, y: TrackLayout.top,
            width: bounds.width - 2 * TrackLayout.left, height: TrackLayout.thumb.height
        )
        let frame = NSBezierPath(roundedRect: area, xRadius: 8, yRadius: 8)
        if dropGap != nil {
            Palette.redSoft.setFill()
            frame.fill()
        }
        (dropGap == nil ? Palette.lineStrong : Palette.red).setStroke()
        frame.lineWidth = 2
        frame.setLineDash([6, 5], count: 2, phase: 0)
        frame.stroke()
        write("Drop PDFs or images here", in: area, size: 14, color: Palette.quiet)
    }

    private func drawFrame(_ index: Int, around area: NSRect) {
        let isCurrent = index == deck.current
        if isCurrent {
            let ring = NSBezierPath(roundedRect: area.insetBy(dx: -4, dy: -4), xRadius: 7, yRadius: 7)
            ring.lineWidth = 3
            Palette.red.setStroke()
            ring.stroke()
        }
        let below = NSRect(x: area.minX, y: area.maxY + 5, width: area.width, height: 16)
        write(String(index + 1), in: below, size: 12, bold: isCurrent, color: isCurrent ? Palette.ink : Palette.quiet)
    }

    private func drawPicture(_ index: Int, in area: NSRect, opacity: CGFloat) {
        let slide = deck.slides[index]
        let scale = window?.backingScaleFactor ?? 2
        let pixels = CGSize(width: TrackLayout.thumb.width * scale, height: TrackLayout.thumb.height * scale)
        let frame = NSBezierPath(roundedRect: area, xRadius: 4, yRadius: 4)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(opacity)
        Palette.stage.setFill()
        frame.fill()
        switch renderer.picture(model.show.path(of: slide), page: slide.page, size: pixels) {
        case .image(let image):
            let fit = min(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
            let size = NSSize(width: CGFloat(image.width) * fit, height: CGFloat(image.height) * fit)
            let place = NSRect(
                x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height
            )
            NSGraphicsContext.saveGraphicsState()
            frame.addClip()
            NSImage(cgImage: image, size: size).draw(
                in: place, from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true, hints: nil
            )
            NSGraphicsContext.restoreGraphicsState()
        case .problem(let text):
            write(text, in: area.insetBy(dx: 6, dy: 4), size: 11, color: Palette.danger)
        case nil:
            break
        }
        Palette.lineStrong.setStroke()
        frame.lineWidth = 1
        frame.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Centered text, on several lines if needed.
    private func write(_ text: String, in area: NSRect, size: CGFloat, bold: Bool = false, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let line = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular),
            .foregroundColor: color,
            .paragraphStyle: style,
        ])
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        let height = min(line.boundingRect(with: area.size, options: options).height, area.height)
        line.draw(
            with: NSRect(x: area.minX, y: area.midY - height / 2, width: area.width, height: height), options: options
        )
    }

    // MARK: Moving slides

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        pressedAt = convert(event.locationInWindow, from: nil)
        if model.isLive {  // only jumping to a slide, nothing is edited
            if let index = layout_.slide(at: pressedAt) { model.select(index) }
            return
        }
        if let (id, grip) = bar(at: pressedAt) {
            held = (id, grip)
            model.selectBlock(id)
            return
        }
        pressed = layout_.slide(at: pressedAt)
        if let pressed { model.select(pressed) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard pressed != nil || held != nil else { return }
        mouse = event.locationInWindow
        let point = convert(mouse, from: nil)
        if held != nil {
            if heldRange == nil, abs(point.x - pressedAt.x) < 4 { return }
            dragBlock(to: point)
            startScrolling()
            return
        }
        if ghostAt == nil, hypot(point.x - pressedAt.x, point.y - pressedAt.y) < 4 { return }
        drag(to: point)
        startScrolling()
    }

    private func drag(to point: NSPoint) {
        ghostAt = point
        dropGap = layout_.gap(at: point.x)
        needsDisplay = true
    }

    private func dragBlock(to point: NSPoint) {
        guard let held, let column = layout_.column(at: point.x) else { return }
        switch held.grip {
        case .first: heldRange = deck.stretched(held.id, firstTo: column)
        case .last: heldRange = deck.stretched(held.id, lastTo: column)
        case .whole:
            let steps = Int(((point.x - pressedAt.x) / TrackLayout.step).rounded())
            heldRange = deck.shifted(held.id, by: steps)
        }
        needsDisplay = true
    }

    /// The block under a point, and whether one of its ends was hit.
    private func bar(at point: NSPoint) -> (Block.ID, Grip)? {
        for block in deck.blocks {
            guard let range = deck.range(of: block.id) else { continue }
            let bar = layout_.bar(range)
            guard bar.insetBy(dx: -4, dy: 0).contains(point) else { continue }
            if point.x < bar.minX + 12 { return (block.id, .first) }
            return (block.id, point.x > bar.maxX - 12 ? .last : .whole)
        }
        return nil
    }

    /// Shows at both ends of a block that they can be pulled.
    override func resetCursorRects() {
        guard !model.isLive else { return }
        for block in deck.blocks {
            guard let range = deck.range(of: block.id) else { continue }
            let bar = layout_.bar(range)
            for x in [bar.minX - 4, bar.maxX - 12] {
                addCursorRect(NSRect(x: x, y: bar.minY, width: 16, height: bar.height), cursor: .resizeLeftRight)
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        if let held {
            let range = heldRange
            endDrag()
            if let range { model.placeBlock(held.id, on: range) }
            return
        }
        let source = pressed, gap = dropGap, dragged = ghostAt != nil
        endDrag()
        if dragged, let source, let gap { model.move(source, toGap: gap) }
    }

    private func endDrag() {
        incoming = nil
        dropSlide = nil
        held = nil
        heldRange = nil
        pressed = nil
        ghostAt = nil
        dropGap = nil
        scrollTimer?.invalidate()
        scrollTimer = nil
        needsDisplay = true
    }

    /// Scrolls for as long as a drag stays near the left or right border.
    private func startScrolling() {
        guard scrollTimer == nil else { return }
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scrollNearBorder() }
        }
        RunLoop.main.add(timer, forMode: .common)
        scrollTimer = timer
    }

    private func scrollNearBorder() {
        guard let scroll = enclosingScrollView as? TimelineScroll else { return }
        let x = scroll.convert(mouse, from: nil).x
        let edge: CGFloat = 60, width = scroll.bounds.width
        let speed = x < edge ? -min(edge - x, edge) / 4 : x > width - edge ? min(x - width + edge, edge) / 4 : 0
        guard speed != 0 else { return }
        scroll.scroll(by: speed)
        let point = convert(mouse, from: nil)
        if ghostAt != nil {
            drag(to: point)
        } else if heldRange != nil {
            dragBlock(to: point)
        } else {
            showDrop(at: point)
        }
    }

    // MARK: Files and blocks from outside

    private func paths(_ info: NSDraggingInfo) -> [String] {
        let found = info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        return found.map(\.path).filter(Renderer.canShow)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if model.isLive { return [] }
        if sender.draggingPasteboard.types?.contains(.buzzBlock) == true {
            incoming = .block
        } else if !paths(sender).isEmpty {
            incoming = .files
        } else {
            return []
        }
        startScrolling()
        return draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard incoming != nil else { return [] }
        mouse = sender.draggingLocation
        showDrop(at: convert(mouse, from: nil))
        return dropGap == nil && dropSlide == nil ? [] : .copy
    }

    private func showDrop(at point: NSPoint) {
        switch incoming {
        case .files: dropGap = layout_.gap(at: point.x)
        case .block: dropSlide = layout_.column(at: point.x).flatMap { deck.canAddBlock(at: $0) ? $0 : nil }
        case nil: break
        }
        needsDisplay = true
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { endDrag() }
    override func draggingEnded(_ sender: NSDraggingInfo) { endDrag() }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        showDrop(at: convert(sender.draggingLocation, from: nil))
        let gap = dropGap, slide = dropSlide
        endDrag()
        if let slide {
            window?.makeFirstResponder(self)
            model.addBlock(at: slide)
            return true
        }
        let found = paths(sender)
        guard let gap, !found.isEmpty else { return false }
        model.add(found, at: gap)
        return true
    }

    // MARK: Removing

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53 where ghostAt != nil || held != nil:  // Esc
            endDrag()
        case 51, 117:  // Delete, forward Delete
            guard ghostAt == nil, held == nil, !model.isLive else { return }
            if let block = model.selectedBlock {
                model.removeBlock(block.id)
            } else if let current = deck.current {
                model.remove(current)
            }
        default:
            super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard ghostAt == nil, held == nil, !model.isLive else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        if let (id, _) = bar(at: point) {
            model.selectBlock(id)
            let menu = NSMenu()
            let item = NSMenuItem(title: "Remove Block", action: #selector(removeBlockFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            menu.addItem(item)
            return menu
        }
        guard let index = layout_.slide(at: point) else { return nil }
        model.select(index)
        let menu = NSMenu()
        let item = NSMenuItem(title: "Remove from Show", action: #selector(removeFromMenu(_:)), keyEquivalent: "")
        item.target = self
        item.tag = index
        menu.addItem(item)
        return menu
    }

    @objc private func removeFromMenu(_ item: NSMenuItem) { model.remove(item.tag) }

    @objc private func removeBlockFromMenu(_ item: NSMenuItem) {
        if let id = item.representedObject as? Block.ID { model.removeBlock(id) }
    }

    // MARK: Names

    private var tips: [NSString] = []  // AppKit does not keep them alive by itself

    private func updateToolTips() {
        let labels = deck.slides.map { $0.label as NSString }
        guard labels != tips else { return }
        removeAllToolTips()
        tips = labels
        for (index, label) in tips.enumerated() {
            addToolTip(layout_.rect(of: index), owner: label, userData: nil)
        }
    }
}
