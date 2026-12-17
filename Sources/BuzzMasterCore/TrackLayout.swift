#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Where the slides sit in the timeline.
public struct TrackLayout: Equatable {
    public static let thumb = CGSize(width: 128, height: 72)
    public static let gap: CGFloat = 14
    public static let left: CGFloat = 18
    public static let top: CGFloat = 16
    public static let labelHeight: CGFloat = 22
    public static let step = thumb.width + gap

    public var count: Int
    public init(count: Int) { self.count = count }

    public var width: CGFloat {
        count == 0 ? 0 : 2 * Self.left + CGFloat(count) * Self.step - Self.gap
    }

    public func rect(of index: Int) -> CGRect {
        CGRect(origin: CGPoint(x: Self.left + CGFloat(index) * Self.step, y: Self.top), size: Self.thumb)
    }

    /// The slide under a point; its number below belongs to it.
    public func slide(at point: CGPoint) -> Int? {
        let index = Int(((point.x - Self.left) / Self.step).rounded(.down))
        guard index >= 0, index < count else { return nil }
        var area = rect(of: index)
        area.size.height += Self.labelHeight
        return area.contains(point) ? index : nil
    }

    /// The gap nearest to x: 0 is before the first slide, `count` after the last.
    public func gap(at x: CGFloat) -> Int {
        let gap = ((x - Self.left + Self.gap / 2) / Self.step).rounded()
        return min(max(Int(gap), 0), count)
    }

    /// The middle of a gap, where the drop marker is drawn.
    public func x(ofGap gap: Int) -> CGFloat {
        Self.left + CGFloat(gap) * Self.step - Self.gap / 2
    }

    /// The slide above x, also between two slides. Used while blocks are dragged.
    public func column(at x: CGFloat) -> Int? {
        guard count > 0 else { return nil }
        let column = Int(((x - Self.left + Self.gap / 2) / Self.step).rounded(.down))
        return min(max(column, 0), count - 1)
    }

    /// The bar of a block under its slides.
    public func bar(_ range: ClosedRange<Int>) -> CGRect {
        let first = rect(of: range.lowerBound), last = rect(of: range.upperBound)
        return CGRect(x: first.minX, y: first.maxY + Self.labelHeight + 4, width: last.maxX - first.minX, height: 32)
    }
}
