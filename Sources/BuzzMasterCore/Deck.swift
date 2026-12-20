/// The slides and blocks of the open show, and which slide is selected.
///
/// A slide belongs to one block at most, and the slides of a block always
/// stand next to each other.
public struct Deck: Equatable {
    public private(set) var slides: [Slide]
    public private(set) var blocks: [Block]
    public private(set) var current: Int?

    public init(slides: [Slide] = [], blocks: [Block] = [], current: Int? = 0) {
        self.slides = slides
        self.blocks = blocks
        self.current = nil
        repair()
        select(current ?? 0)
    }

    /// True if there is something to save that `other` does not have.
    public func differs(from other: Deck) -> Bool {
        slides != other.slides || blocks != other.blocks
    }

    // MARK: Selecting

    /// Selects a slide; a number outside the show picks the nearest one.
    public mutating func select(_ index: Int) {
        current = slides.isEmpty ? nil : min(max(index, 0), slides.count - 1)
    }

    public var hasPrevious: Bool { (current ?? 0) > 0 }
    public var hasNext: Bool { current.map { $0 + 1 < slides.count } ?? false }

    public mutating func step(_ by: Int) {
        if let current { select(current + by) }
    }

    // MARK: Slides

    /// Inserts slides into the gap before slide number `gap` and selects the first.
    public mutating func insert(_ new: [Slide], at gap: Int) {
        guard !new.isEmpty else { return }
        let place = min(max(gap, 0), slides.count)
        let around = blockAround(gap: place)
        slides.insert(contentsOf: new.map { slide in
            var slide = slide
            slide.block = around
            return slide
        }, at: place)
        select(place)
    }

    /// Moves a slide into a gap and selects it. Returns false if it stays where it is.
    ///
    /// A block with only this slide moves along. Otherwise the slide leaves its
    /// block, unless it lands next to it. Inside another block, it joins that one.
    @discardableResult
    public mutating func move(_ source: Int, toGap gap: Int) -> Bool {
        guard slides.indices.contains(source), (0...slides.count).contains(gap),
              gap != source, gap != source + 1 else { return false }
        var slide = slides.remove(at: source)
        let target = gap > source ? gap - 1 : gap
        if let around = blockAround(gap: target) {
            slide.block = around
        } else if let own = slide.block, let rest = range(of: own), target != rest.lowerBound, target != rest.upperBound + 1 {
            slide.block = nil
        }
        slides.insert(slide, at: target)
        removeEmptyBlocks()
        select(target)
        return true
    }

    public mutating func remove(_ index: Int) {
        guard slides.indices.contains(index) else { return }
        slides.remove(at: index)
        removeEmptyBlocks()
        select(index)
    }

    // MARK: Blocks

    public func block(_ id: Block.ID) -> Block? { blocks.first { $0.id == id } }

    /// The block under a slide, if it has one.
    public func block(at index: Int?) -> Block? {
        guard let index, slides.indices.contains(index), let id = slides[index].block else { return nil }
        return block(id)
    }

    /// The slides of a block.
    public func range(of id: Block.ID) -> ClosedRange<Int>? {
        guard let first = slides.firstIndex(where: { $0.block == id }),
              let last = slides.lastIndex(where: { $0.block == id }) else { return nil }
        return first...last
    }

    public func canAddBlock(at index: Int) -> Bool {
        slides.indices.contains(index) && slides[index].block == nil
    }

    /// Puts a block under one slide that has none yet.
    public mutating func add(_ block: Block, at index: Int) {
        guard canAddBlock(at: index) else { return }
        slides[index].block = block.id
        blocks.append(block)
    }

    public mutating func removeBlock(_ id: Block.ID) {
        for index in slides.indices where slides[index].block == id { slides[index].block = nil }
        removeEmptyBlocks()
    }

    /// Changes answer time and points, kept within sensible limits.
    public mutating func set(_ id: Block.ID, seconds: Int? = nil, points: Int? = nil) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        if let seconds { blocks[index].seconds = seconds.limited(to: Block.secondsAllowed) }
        if let points { blocks[index].points = points.limited(to: Block.pointsAllowed) }
    }

    /// How long a wrong team is locked: nil means until Reset.
    public mutating func setLock(_ id: Block.ID, seconds: Int?) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        blocks[index].lockSeconds = seconds?.limited(to: Block.lockAllowed)
    }

    /// Where a block ends up when its first slide is dragged to `index`.
    public func stretched(_ id: Block.ID, firstTo index: Int) -> ClosedRange<Int>? {
        guard let now = range(of: id), let free = space(of: id) else { return nil }
        return index.limited(to: free.lowerBound...now.upperBound)...now.upperBound
    }

    /// Where a block ends up when its last slide is dragged to `index`.
    public func stretched(_ id: Block.ID, lastTo index: Int) -> ClosedRange<Int>? {
        guard let now = range(of: id), let free = space(of: id) else { return nil }
        return now.lowerBound...index.limited(to: now.lowerBound...free.upperBound)
    }

    /// Where a block ends up when all of it is dragged sideways.
    public func shifted(_ id: Block.ID, by steps: Int) -> ClosedRange<Int>? {
        guard let now = range(of: id), let free = space(of: id) else { return nil }
        let length = now.count
        let first = (now.lowerBound + steps).limited(to: free.lowerBound...(free.upperBound - length + 1))
        return first...(first + length - 1)
    }

    /// Puts an existing block under other slides. Slides of other blocks stay untouched.
    public mutating func place(_ id: Block.ID, on range: ClosedRange<Int>) {
        guard block(id) != nil, range.lowerBound >= 0, range.upperBound < slides.count,
              slides[range].allSatisfy({ $0.block == nil || $0.block == id }) else { return }
        for index in slides.indices where slides[index].block == id { slides[index].block = nil }
        for index in range { slides[index].block = id }
    }

    /// The slides a block can use without touching its neighbors.
    private func space(of id: Block.ID) -> ClosedRange<Int>? {
        guard var free = range(of: id) else { return nil }
        while free.lowerBound > 0, slides[free.lowerBound - 1].block == nil {
            free = (free.lowerBound - 1)...free.upperBound
        }
        while free.upperBound < slides.count - 1, slides[free.upperBound + 1].block == nil {
            free = free.lowerBound...(free.upperBound + 1)
        }
        return free
    }

    /// The block on both sides of a gap, if it is the same one.
    private func blockAround(gap: Int) -> Block.ID? {
        guard gap > 0, gap < slides.count, slides[gap - 1].block == slides[gap].block else { return nil }
        return slides[gap].block
    }

    private mutating func removeEmptyBlocks() {
        let used = Set(slides.compactMap(\.block))
        blocks.removeAll { !used.contains($0.id) }
    }

    /// Makes sure a file edited by hand cannot break the rules above.
    private mutating func repair() {
        var known = Set<Block.ID>()
        blocks = blocks.filter { known.insert($0.id).inserted }
        for block in blocks {
            set(block.id, seconds: block.seconds, points: block.points)
            setLock(block.id, seconds: block.lockSeconds)
        }
        var finished = Set<Block.ID>()
        var last: Block.ID?
        for index in slides.indices {
            if let id = slides[index].block, !known.contains(id) || finished.contains(id) {
                slides[index].block = nil
            }
            if let last, last != slides[index].block { finished.insert(last) }
            last = slides[index].block
        }
        removeEmptyBlocks()
    }
}

extension Int {
    func limited(to range: ClosedRange<Int>) -> Int { Swift.min(Swift.max(self, range.lowerBound), range.upperBound) }
}
