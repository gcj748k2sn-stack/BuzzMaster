import BuzzMasterCore
import SwiftUI

struct SlidesView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TopBar(model: model)
                Divider().overlay(Color.line)
                PreviewArea(model: model, renderer: model.large)
                Divider().overlay(Color.line)
                Strip(model: model)
                Divider().overlay(Color.line)
                Timeline(model: model, renderer: model.thumbs)
                    .frame(height: 190)
            }
            Divider().overlay(Color.line)
            Group {
                if model.isLive { LivePanel(model: model) } else { Panel(model: model) }
            }
            .frame(width: 250)
        }
    }
}

struct TopBar: View {
    @ObservedObject var model: AppModel
    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 20) {
            TextField("Title", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .bold))
                .focused($typing)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .overlay(
                    RoundedRectangle(cornerRadius: 6).strokeBorder(typing ? Color.buzzRed : .clear)
                )
                .help(model.isLive ? "" : "Click to rename the show")
                .onSubmit { typing = false }
                .disabled(model.isLive)
            if model.isLive {
                Text("LIVE")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(.onBuzzRed)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.buzzRedSoft))
                Button("■  Stop") { model.stopLive() }
                    .buttonStyle(PrimaryButtonStyle())
                    .help("Close the beamer and go back to editing")
            } else {
                Button("▶  Start") { model.startLive() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.deck.slides.isEmpty)
                    .help(model.deck.slides.isEmpty ? "Add slides first" : "Show the slides on the beamer and start the quiz")
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .frame(height: 54)
        .onAppear {
            draft = model.show.title
            startTypingIfWanted()
        }
        .onChange(of: draft) { text in
            // Saved while typing, so nothing is lost when another show is opened.
            if typing { model.rename(to: text) }
        }
        .onChange(of: typing) { now in
            if !now { draft = model.show.title }
        }
        .onChange(of: model.show.id) { _ in draft = model.show.title }
        .onChange(of: model.editingTitle) { _ in startTypingIfWanted() }
    }

    /// After "New show" the title is ready to be typed.
    private func startTypingIfWanted() {
        guard model.editingTitle else { return }
        DispatchQueue.main.async {
            model.editingTitle = false
            typing = true
        }
    }
}

struct PreviewArea: View {
    @ObservedObject var model: AppModel
    @ObservedObject var renderer: Renderer
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { space in
            let area = CGSize(width: max(space.size.width - 52, 1), height: max(space.size.height - 80, 1))
            content(pixels: CGSize(width: area.width * scale, height: area.height * scale))
                .frame(width: area.width, height: area.height)
                .position(x: space.size.width / 2, y: 54 + area.height / 2)
        }
        .background(Color.stage)
        .overlay(alignment: .topLeading) {
            Picker("Preview", selection: $model.previewChoice) {
                ForEach(AppModel.PreviewChoice.allCases, id: \.self) { Text($0.rawValue) }
            }
            .labelsHidden()
            .fixedSize()
            .padding(.leading, 14)
            .padding(.top, 14)
        }
    }

    @ViewBuilder
    private func content(pixels: CGSize) -> some View {
        if let slide = model.previewed {
            // Draw the neighbors as well, so the next slide is there at once.
            let _ = prepareNeighbors(pixels)
            switch renderer.picture(model.show.path(of: slide), page: slide.page, size: pixels) {
            case .image(let image): Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)
            case .problem(let text): note(text)
            case nil: Color.clear
            }
        } else if model.deck.slides.isEmpty {
            note("Link a folder under Sources,\nthen drag a PDF or images into the timeline.")
        } else {
            note("This is the last slide.")
        }
    }

    private func prepareNeighbors(_ pixels: CGSize) {
        guard let current = model.deck.current else { return }
        for index in [current + 1, current + 2, current - 1] where model.deck.slides.indices.contains(index) {
            let slide = model.deck.slides[index]
            _ = renderer.picture(model.show.path(of: slide), page: slide.page, size: pixels)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 16))
            .foregroundColor(.quiet)
            .multilineTextAlignment(.center)
    }
}

/// The thin line between preview and timeline.
struct Strip: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 44) {
            arrow("←", "Previous slide", by: -1).disabled(!model.deck.hasPrevious)
            arrow("→", "Next slide", by: 1).disabled(!model.deck.hasNext)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
    }

    private func arrow(_ key: String, _ text: String, by step: Int) -> some View {
        Button { model.step(step) } label: {
            HStack(spacing: 8) {
                Text(key)
                    .fontWeight(.semibold)
                    .frame(width: 30, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.lineStrong))
                Text(text)
                    .font(.system(size: 13))
                    .foregroundColor(.quiet)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Panel C with its two tabs.
struct Panel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) {
                tab("Sources", selected: model.panelTab == .sources) { model.panelTab = .sources }
                tab("Buzzer settings", selected: model.panelTab == .blocks) { model.panelTab = .blocks }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.stage))

            if model.panelTab == .sources {
                Button(model.show.folder == nil ? "Link Folder…" : "Change Folder…", action: chooseFolder)
                    .buttonStyle(OutlineButtonStyle())
                VStack(alignment: .leading, spacing: 4) {
                    if let folder = model.show.folder {
                        Text((folder as NSString).lastPathComponent).fontWeight(.semibold).lineLimit(1).truncationMode(.middle).help(folder)
                    }
                    Text(model.folderHint).font(.system(size: 13)).foregroundColor(.quiet)
                }
                FileTable(files: model.files) { model.add([$0], at: model.deck.slides.count) }
            } else {
                BlockSettings(model: model)
            }
        }
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(RowButtonStyle(
                selected: selected, selectedFill: .white, radius: 6,
                padding: EdgeInsets(top: 6, leading: 2, bottom: 6, trailing: 2), alignment: .center
            ))
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(selected ? .ink : .quiet)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Link"
        panel.message = "Choose the folder with your PDFs and images."
        if let folder = model.show.folder { panel.directoryURL = URL(fileURLWithPath: folder) }
        if panel.runModal() == .OK, let url = panel.url { model.link(folder: url.path) }
    }
}

/// Panel C, tab Buzzer settings: the block to drag, and the settings of the selected one.
struct BlockSettings: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Drag the block under a slide. Buzzers work only there.").hintStyle()
            BlockTile { if let current = model.deck.current { model.addBlock(at: current) } }
                .frame(height: 44)
                .help("Drag it under a slide, or double-click to add it to the current one")

            if let block = model.selectedBlock {
                Text("Selected block").font(.system(size: 13, weight: .semibold)).padding(.top, 14)
                NumberRow(title: "Answer time", unit: "s", value: block.seconds, step: 5, allowed: Block.secondsAllowed) {
                    model.setBlock(block.id, seconds: $0)
                }
                NumberRow(title: "Points", unit: nil, value: block.points, step: 5, allowed: Block.pointsAllowed) {
                    model.setBlock(block.id, points: $0)
                }
                LockSetting(model: model, block: block)
                Button("Remove Block") { model.removeBlock(block.id) }
                    .buttonStyle(OutlineButtonStyle())
                    .padding(.top, 4)
            } else if !model.deck.blocks.isEmpty {
                Text("Click a block in the timeline to change its answer time, points and lock.")
                    .hintStyle()
                    .padding(.top, 14)
            }
        }
        .id(model.selectedBlockID)  // a number being typed never ends up in another block
    }
}

extension Text {
    func hintStyle() -> some View {
        font(.system(size: 13)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true)
    }
}

struct NumberRow: View {
    let title: String
    let unit: String?
    let value: Int
    let step: Int
    let allowed: ClosedRange<Int>
    let set: (Int) -> Void

    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(title).fontWeight(.semibold)
            Spacer()
            TextField(title, text: $draft)
                .focused($typing)
                .onSubmit { typing = false }
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 54)
            if let unit { Text(unit).foregroundColor(.quiet) }
            Stepper(title, onIncrement: { typing = false; set(next(up: true)) }, onDecrement: { typing = false; set(next(up: false)) })
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.line))
        .onAppear { draft = String(value) }
        .onChange(of: draft) { text in
            // Used while typing, so a click elsewhere loses nothing.
            if typing, let number = Int(text.trimmingCharacters(in: .whitespaces)), number != value { set(number) }
        }
        .onChange(of: typing) { now in
            if !now { draft = String(value) }
        }
        .onChange(of: value) { new in
            if !typing { draft = String(new) }
        }
    }

    /// The next multiple of the step: 1, 5, 10, 15 ...
    private func next(up: Bool) -> Int {
        let target = up ? (value / step + 1) * step : ((value + step - 1) / step - 1) * step
        return min(max(target, allowed.lowerBound), allowed.upperBound)
    }
}

/// The files of the linked folder. One or several can be dragged into the timeline.
struct FileTable: NSViewRepresentable {
    let files: [String]
    let add: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let table = NSTableView()
        let column = NSTableColumn(identifier: .init("file"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 34
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.style = .plain
        table.backgroundColor = .white
        table.allowsMultipleSelection = true
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.setDraggingSourceOperationMask(.copy, forLocal: true)
        table.setDraggingSourceOperationMask([], forLocal: false)
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.doubleClicked(_:))

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.add = add
        guard context.coordinator.files != files, let table = scroll.documentView as? NSTableView else { return }
        context.coordinator.files = files
        table.reloadData()
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var files: [String] = []
        var add: (String) -> Void = { _ in }

        func numberOfRows(in tableView: NSTableView) -> Int { files.count }

        func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
            let path = files[row]
            let label = NSTextField(labelWithString: (path as NSString).lastPathComponent)
            label.font = .systemFont(ofSize: 13)
            label.lineBreakMode = .byTruncatingMiddle
            label.toolTip = label.stringValue
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let icon = NSImageView(image: NSWorkspace.shared.icon(forFile: path))
            let cell = NSTableCellView()
            for view in [icon, label] {
                view.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(view)
                view.centerYAnchor.constraint(equalTo: cell.centerYAnchor).isActive = true
            }
            cell.textField = label
            NSLayoutConstraint.activate([
                icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                icon.widthAnchor.constraint(equalToConstant: 22),
                icon.heightAnchor.constraint(equalToConstant: 22),
                label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            ])
            return cell
        }

        func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            URL(fileURLWithPath: files[row]) as NSURL
        }

        @objc func doubleClicked(_ table: NSTableView) {
            if files.indices.contains(table.clickedRow) { add(files[table.clickedRow]) }
        }
    }
}

/// What happens to a team that answered wrong.
struct LockSetting: View {
    @ObservedObject var model: AppModel
    let block: Block

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("After a wrong answer").fontWeight(.semibold)
            Picker("After a wrong answer", selection: Binding(
                get: { block.lockSeconds != nil },
                set: { timed in model.setLock(block.id, seconds: timed ? Block.lockSuggested : nil) }
            )) {
                Text("Locked until Reset").tag(false)
                Text("Locked for a while").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.radioGroup)
            if let seconds = block.lockSeconds {
                NumberRow(title: "Locked for", unit: "s", value: seconds, step: 5, allowed: Block.lockAllowed) {
                    model.setLock(block.id, seconds: $0)
                }
            }
        }
        .padding(.top, 6)
    }
}
