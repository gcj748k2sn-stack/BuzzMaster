/// The slides of the open show and which one is selected.
public struct Deck: Equatable {
    public private(set) var slides: [Slide]
    public private(set) var current: Int?

    public init(slides: [Slide] = [], current: Int? = 0) {
        self.slides = slides
        self.current = nil
        select(current ?? 0)
    }

    /// Selects a slide; a number outside the show picks the nearest one.
    public mutating func select(_ index: Int) {
        current = slides.isEmpty ? nil : min(max(index, 0), slides.count - 1)
    }

    public var hasPrevious: Bool { (current ?? 0) > 0 }
    public var hasNext: Bool { current.map { $0 + 1 < slides.count } ?? false }

    public mutating func step(_ by: Int) {
        if let current { select(current + by) }
    }

    /// Inserts slides into the gap before slide number `gap` and selects the first.
    public mutating func insert(_ new: [Slide], at gap: Int) {
        guard !new.isEmpty else { return }
        let place = min(max(gap, 0), slides.count)
        slides.insert(contentsOf: new, at: place)
        select(place)
    }

    /// Moves a slide into a gap and selects it. Returns false if it stays where it is.
    @discardableResult
    public mutating func move(_ source: Int, toGap gap: Int) -> Bool {
        guard slides.indices.contains(source), (0...slides.count).contains(gap),
              gap != source, gap != source + 1 else { return false }
        let slide = slides.remove(at: source)
        let target = gap > source ? gap - 1 : gap
        slides.insert(slide, at: target)
        select(target)
        return true
    }

    public mutating func remove(_ index: Int) {
        guard slides.indices.contains(index) else { return }
        slides.remove(at: index)
        select(index)
    }
}
