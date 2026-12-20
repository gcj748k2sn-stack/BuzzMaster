import AppKit
import BuzzMasterCore

/// Everything the window shows, and everything the user can do to it.
@MainActor
final class AppModel: ObservableObject {
    enum Section { case devices, slides }
    enum PanelTab { case sources, blocks }
    enum PreviewChoice: String, CaseIterable { case current = "Current", next = "Next" }

    struct Message: Identifiable {
        let id = UUID()
        let title: String
        let text: String
    }

    @Published var section = Section.slides
    @Published var panelTab = PanelTab.sources
    @Published var previewChoice = PreviewChoice.current
    @Published var message: Message?
    @Published var editingTitle = false
    @Published private(set) var shows: [Show] = []
    @Published private(set) var show: Show
    @Published private(set) var deck: Deck
    @Published private(set) var selectedBlockID: Block.ID?
    @Published private(set) var files: [String] = []
    @Published private(set) var folderHint = ""

    // Live mode
    @Published private(set) var isLive = false
    @Published private(set) var teams: [Team]
    @Published private(set) var round: Round
    /// Said in the live panel when there is no second display.
    @Published private(set) var beamerNote: String?
    /// One brightness for all buzzer lights, in percent.
    @Published var brightness: Int {
        didSet {
            let limited = min(max(brightness, Self.brightnessAllowed.lowerBound), Self.brightnessAllowed.upperBound)
            if brightness != limited { brightness = limited }
            defaults.set(brightness, forKey: "brightness")
        }
    }
    static let brightnessAllowed = 10...100

    let thumbs = Renderer(limit: 600)
    let large = Renderer(limit: 12)
    let beamerPictures = Renderer(limit: 8)
    weak var undoManager: UndoManager?
    /// A steady clock in seconds. Buzzer presses and answer times are counted on it.
    var clock: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    private let store: ShowStore
    private let teamStore: TeamStore
    private let defaults: UserDefaults
    private var watcher: FolderWatcher?
    private var lastMerge: String?
    private var beamer: Beamer?
    private var liveTimer: Timer?
    private var awake: NSObjectProtocol?

    init(data: URL, defaults: UserDefaults = .standard) throws {
        let store = try ShowStore(folder: data.appendingPathComponent("shows"))
        self.store = store
        self.defaults = defaults
        let teamStore = TeamStore(file: data.appendingPathComponent("teams.json"))
        self.teamStore = teamStore
        teams = teamStore.load()
        round = Round(teams: Array(Team.numbers))
        let saved = defaults.integer(forKey: "brightness")
        brightness = saved == 0 ? 60 : saved
        var (loaded, problems) = store.loadAll()
        if loaded.isEmpty {
            let first = Show()
            try store.save(first)
            loaded = [first]
        }
        let last = defaults.string(forKey: "lastShow")
        let opened = loaded.first { $0.id == last } ?? loaded[0]
        shows = loaded
        show = opened
        deck = Deck(slides: opened.slides, blocks: opened.blocks)
        watchFolder()
        if !problems.isEmpty {
            problems.insert("These files were left untouched:", at: 0)
            message = Message(title: "Some shows could not be opened", text: problems.joined(separator: "\n"))
        }
    }

    /// ~/Library/Application Support/BuzzMaster
    static func standardFolder() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("BuzzMaster")
    }

    // MARK: Shows

    func open(_ id: Show.ID) {
        guard !isLive || id == show.id else { return }
        section = .slides
        lastMerge = nil
        guard id != show.id, let next = shows.first(where: { $0.id == id }) else { return }
        undoManager?.removeAllActions(withTarget: self)
        show = next
        deck = Deck(slides: next.slides, blocks: next.blocks)
        selectedBlockID = nil
        defaults.set(id, forKey: "lastShow")
        watchFolder()
    }

    func newShow() {
        guard !isLive else { return }
        let new = Show()
        shows = (shows + [new]).sortedByTitle()
        write(new)
        open(new.id)
        editingTitle = true
    }

    func rename(to text: String) {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isLive, !title.isEmpty, title != show.title else { return }
        show.title = title
        save()
    }

    func delete(_ id: Show.ID) {
        guard !isLive, let gone = shows.first(where: { $0.id == id }) else { return }
        let file = store.file(of: gone)
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.trashItem(at: file, resultingItemURL: nil)
            }
        } catch {
            message = Message(title: "Not deleted", text: error.localizedDescription)
            return
        }
        let before = section
        shows.removeAll { $0.id == id }
        if shows.isEmpty {
            let new = Show()
            shows = [new]
            write(new)
        }
        if id == show.id { open(shows[0].id) }
        section = before
    }

    /// Puts the open show back into the list and onto the disk.
    private func save() {
        show.format = Show.currentFormat
        show.slides = deck.slides
        show.blocks = deck.blocks
        shows = (shows.filter { $0.id != show.id } + [show]).sortedByTitle()
        write(show)
    }

    private func write(_ show: Show) {
        do {
            try store.save(show)
        } catch {
            message = Message(title: "The show could not be saved", text: error.localizedDescription)
        }
    }

    // MARK: Slides

    func select(_ index: Int) {
        selectedBlockID = nil
        deck.select(index)
    }

    func step(_ by: Int) {
        selectedBlockID = nil
        deck.step(by)
    }

    /// The slide in the preview, or nil if there is none.
    var previewed: Slide? {
        guard let current = deck.current else { return nil }
        let index = previewChoice == .current ? current : current + 1
        return deck.slides.indices.contains(index) ? deck.slides[index] : nil
    }

    func add(_ paths: [String], at gap: Int) {
        var slides: [Slide] = [], problems: [String] = []
        for path in paths where Renderer.canShow(path) {
            let name = show.storedName(path)
            guard Renderer.isPDF(path) else {
                slides.append(Slide(file: name))
                continue
            }
            switch PictureWorker.open(path) {
            case .success(let pdf): slides += (0..<pdf.numberOfPages).map { Slide(file: name, page: $0) }
            case .failure(let problem): problems.append(problem.text)
            }
        }
        if !slides.isEmpty { change("Add Slides") { $0.insert(slides, at: gap) } }
        if !problems.isEmpty { message = Message(title: "Not added", text: problems.joined(separator: "\n")) }
    }

    func move(_ source: Int, toGap gap: Int) { change("Move Slide") { $0.move(source, toGap: gap) } }
    func remove(_ index: Int) { change("Remove Slide") { $0.remove(index) } }

    /// Changes with the same `mergeAs` in a row, like typing a number, are undone together.
    private func change(_ name: String, mergeAs merge: String? = nil, _ edit: (inout Deck) -> Void) {
        guard !isLive else { return }  // nothing can be edited while live
        var new = deck
        edit(&new)
        guard new.differs(from: deck) else { return }
        if let merge, merge == lastMerge {
            deck = new
            save()
        } else {
            replaceDeck(with: new, name)
            lastMerge = merge
        }
    }

    /// Undoing calls this again with the old slides, which also gives redo.
    private func replaceDeck(with new: Deck, _ name: String) {
        let old = deck
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.replaceDeck(with: old, name) }
        }
        undoManager?.setActionName(name)
        lastMerge = nil
        deck = new
        save()
    }

    // MARK: Blocks

    var selectedBlock: Block? { selectedBlockID.flatMap(deck.block) }

    func selectBlock(_ id: Block.ID) {
        guard !isLive else { return }
        lastMerge = nil
        selectedBlockID = id
        panelTab = .blocks
    }

    func addBlock(at index: Int) {
        guard !isLive, deck.canAddBlock(at: index) else { return }
        let block = Block()
        change("Add Block") { $0.add(block, at: index) }
        selectBlock(block.id)
    }

    func placeBlock(_ id: Block.ID, on range: ClosedRange<Int>) { change("Move Block") { $0.place(id, on: range) } }
    func removeBlock(_ id: Block.ID) { change("Remove Block") { $0.removeBlock(id) } }
    func setBlock(_ id: Block.ID, seconds: Int? = nil, points: Int? = nil) {
        let field = id + (seconds == nil ? " points" : " seconds")
        change("Change Block", mergeAs: field) { $0.set(id, seconds: seconds, points: points) }
    }

    /// nil locks a wrong team until Reset.
    func setLock(_ id: Block.ID, seconds: Int?) {
        change("Change Block", mergeAs: id + " lock") { $0.setLock(id, seconds: seconds) }
    }

    // MARK: Live

    /// The block under the current slide; buzzers count only there.
    var currentBlock: Block? { deck.block(at: deck.current) }
    var currentSlide: Slide? { deck.current.map { deck.slides[$0] } }

    func team(_ number: Int) -> Team? { teams.first { $0.number == number } }

    /// Opens the beamer, sets all points to 0 and opens the round.
    func startLive() {
        guard !isLive else { return }
        window()?.makeFirstResponder(nil)  // a title or number being typed is finished first
        // Edits are not possible while live, so neither is undoing them.
        undoManager?.removeAllActions(withTarget: self)
        lastMerge = nil
        selectedBlockID = nil
        isLive = true
        teams = teams.map { Team(number: $0.number, name: $0.name, points: 0) }
        saveTeams()
        round = Round(teams: teams.map(\.number))
        awake = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .userInitiated], reason: "A quiz is running"
        )
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        liveTimer = timer
        beamer = Beamer(model: self)
    }

    func stopLive() {
        guard isLive else { return }
        beamer?.close()
        beamer = nil
        beamerNote = nil
        liveTimer?.invalidate()
        liveTimer = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
        round.reset()
        isLive = false
    }

    /// Called by the beamer when the displays change.
    func setBeamerNote(_ note: String?) {
        if beamerNote != note { beamerNote = note }
    }

    /// A buzzer was pressed. `time` is the press time on `clock`, if known.
    func buzz(_ number: Int, pressedAt time: TimeInterval? = nil) {
        guard isLive else { return }
        let now = clock()
        round.press(team: number, at: time ?? now, arrived: now, block: currentBlock)
    }

    func judgeRight() {
        guard let result = round.right(on: currentSlide?.id) else { return }
        setPoints(result.team, (team(result.team)?.points ?? 0) + result.points)
    }

    func judgeWrong() { round.wrong(now: clock()) }

    func resetRound() { round.reset() }

    /// Also used to correct points by hand.
    func setPoints(_ number: Int, _ points: Int) {
        guard let index = teams.firstIndex(where: { $0.number == number }) else { return }
        let limited = min(max(points, Team.pointsAllowed.lowerBound), Team.pointsAllowed.upperBound)
        guard teams[index].points != limited else { return }
        teams[index].points = limited
        saveTeams()
    }

    /// Changes `round` only when something happens, so the window is not redrawn all the time.
    /// Called by a timer while live, and by tests.
    func tick() {
        var next = round
        _ = next.update(now: clock())
        if next != round { round = next }
    }

    private func saveTeams() {
        do {
            try teamStore.save(teams)
        } catch {
            message = Message(title: "The points could not be saved", text: error.localizedDescription)
        }
    }

    /// The main window, not the beamer.
    func window() -> NSWindow? {
        NSApp.windows.first { !($0 is BeamerWindow) && $0.isVisible && $0.contentView != nil }
    }

    // MARK: Sources

    func link(folder: String) {
        guard !isLive else { return }
        // Older steps refer to the previous folder.
        undoManager?.removeAllActions(withTarget: self)
        show.slides = deck.slides
        show.link(folder: folder)
        deck = Deck(slides: show.slides, blocks: deck.blocks, current: deck.current)
        save()
        watchFolder()
    }

    private func watchFolder() {
        watcher = show.folder.flatMap { path in
            FolderWatcher(path: path) { [weak self] in self?.refreshFiles() }
        }
        refreshFiles()
    }

    private func refreshFiles() {
        guard let folder = show.folder else {
            files = []
            folderHint = "Choose a folder with PDFs or images."
            return
        }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else {
            files = []
            folderHint = "This folder cannot be opened. Was it moved or renamed?"
            return
        }
        files = names
            .filter { !$0.hasPrefix(".") && Renderer.canShow($0) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { (folder as NSString).appendingPathComponent($0) }
        folderHint = files.isEmpty
            ? "No PDFs or images in this folder. Export Canva, Keynote or PowerPoint as PDF first."
            : "Drag files into the timeline."
    }
}

/// Calls back shortly after something in a folder has changed.
@MainActor
final class FolderWatcher {
    private let source: DispatchSourceFileSystemObject
    private let changed: () -> Void
    private var pending: DispatchWorkItem?

    init?(path: String, changed: @escaping () -> Void) {
        let handle = Darwin.open(path, O_EVTONLY)
        guard handle >= 0 else { return nil }
        self.changed = changed
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: handle, eventMask: [.write, .rename, .delete], queue: .main
        )
        source.setCancelHandler { close(handle) }
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.wait() }
        }
        source.resume()
    }

    deinit { source.cancel() }

    /// Copying many files fires many times; call back once it is quiet.
    private func wait() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.changed() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }
}
