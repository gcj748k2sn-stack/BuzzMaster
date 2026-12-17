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

    let thumbs = Renderer(limit: 600)
    let large = Renderer(limit: 12)
    weak var undoManager: UndoManager?

    private let store: ShowStore
    private let defaults: UserDefaults
    private var watcher: FolderWatcher?
    private var lastMerge: String?

    init(data: URL, defaults: UserDefaults = .standard) throws {
        let store = try ShowStore(folder: data.appendingPathComponent("shows"))
        self.store = store
        self.defaults = defaults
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
        let new = Show()
        shows = (shows + [new]).sortedByTitle()
        write(new)
        open(new.id)
        editingTitle = true
    }

    func rename(to text: String) {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != show.title else { return }
        show.title = title
        save()
    }

    func delete(_ id: Show.ID) {
        guard let gone = shows.first(where: { $0.id == id }) else { return }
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
        lastMerge = nil
        selectedBlockID = id
        panelTab = .blocks
    }

    func addBlock(at index: Int) {
        guard deck.canAddBlock(at: index) else { return }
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

    // MARK: Sources

    func link(folder: String) {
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
