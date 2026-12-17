import AppKit
import SwiftUI

extension NSPasteboard.PasteboardType {
    static let buzzBlock = NSPasteboard.PasteboardType("app.buzzmaster.block")
}

/// The "Buzzers active" block in the panel, ready to be dragged onto the timeline.
struct BlockTile: NSViewRepresentable {
    let add: () -> Void

    func makeNSView(context: Context) -> TileView { TileView() }
    func updateNSView(_ view: TileView, context: Context) { view.add = add }

    final class TileView: NSView, NSDraggingSource {
        var add: () -> Void = {}
        private var pressed: NSEvent?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func draw(_ dirtyRect: NSRect) {
            let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
            Palette.redSoft.setFill()
            shape.fill()
            shape.lineWidth = 1.5
            Palette.red.setStroke()
            shape.stroke()
            let text = NSAttributedString(string: "Buzzers active", attributes: [
                .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: Palette.ink,
            ])
            text.draw(at: NSPoint(x: 14, y: bounds.midY - text.size().height / 2))
        }

        override func mouseDown(with event: NSEvent) {
            pressed = event
            if event.clickCount == 2 { add() }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start = pressed else { return }
            let from = start.locationInWindow, now = event.locationInWindow
            guard hypot(now.x - from.x, now.y - from.y) >= 3 else { return }
            pressed = nil
            let content = NSPasteboardItem()
            content.setString("new", forType: .buzzBlock)
            let item = NSDraggingItem(pasteboardWriter: content)
            item.setDraggingFrame(bounds, contents: picture())
            beginDraggingSession(with: [item], event: start, source: self)
        }

        private func picture() -> NSImage {
            let image = NSImage(size: bounds.size)
            if let bitmap = bitmapImageRepForCachingDisplay(in: bounds) {
                cacheDisplay(in: bounds, to: bitmap)
                image.addRepresentation(bitmap)
            }
            return image
        }

        func draggingSession(
            _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
        ) -> NSDragOperation {
            context == .withinApplication ? .copy : []
        }
    }
}
