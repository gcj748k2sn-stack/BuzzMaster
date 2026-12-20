import BuzzMasterCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model)
                .frame(width: 200)
            Divider().overlay(Color.line)
            switch model.section {
            case .devices: DevicesView(model: model)
            case .slides: SlidesView(model: model)
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.ink)
        .background(Color.white)
        .background(WindowEvents(model: model))
        .preferredColorScheme(.light)
        .onAppear { model.undoManager = undoManager }
        .onChange(of: undoManager) { model.undoManager = $0 }
        .alert(item: $model.message) { message in
            Alert(title: Text(message.title), message: Text(message.text))
        }
    }
}

/// Keys and clicks that belong to the whole window.
struct WindowEvents: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> EventView { EventView(model: model) }
    func updateNSView(_ view: EventView, context: Context) {}

    final class EventView: NSView {
        private let model: AppModel
        private var monitor: Any?
        private var closing: NSObjectProtocol?

        init(model: AppModel) {
            self.model = model
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let closing { NotificationCenter.default.removeObserver(closing) }
            monitor = nil
            closing = nil
            guard let window else { return }
            // Closing the main window ends Live mode, so the beamer does not stay behind.
            closing = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.stopLive() }
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
                guard let self, event.window === self.window else { return event }
                return self.handle(event) ? nil : event
            }
            // macOS puts the cursor into the first text field; the arrow keys should work at once.
            DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(nil) }
        }

        /// Returns true if the event is used up.
        func handle(_ event: NSEvent) -> Bool {
            guard let window, window.attachedSheet == nil else { return false }
            let text = window.firstResponder as? NSTextView
            if event.type == .leftMouseDown {
                // A click anywhere else ends typing.
                if let field = text?.delegate as? NSView,
                   !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) {
                    window.makeFirstResponder(nil)
                }
                return false
            }
            let held = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard text == nil, held.isEmpty, model.section == .slides || model.isLive else { return false }
            switch event.keyCode {
            case 123, 116: model.step(-1)  // left arrow, page up (presenter remotes send these)
            case 124, 121: model.step(1)  // right arrow, page down
            default:
                guard model.isLive, let buzzer = Self.buzzerKeys[event.keyCode] else { return false }
                model.buzz(buzzer)  // simulated buzzers, until the receiver is there
            }
            return true
        }

        /// Keys 1 to 9 and 0 on the top row and the number pad, by position, so any keyboard layout works.
        static let buzzerKeys: [UInt16: Int] = [
            18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9, 29: 10,
            83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9, 82: 10,
        ]
    }
}

struct Sidebar: View {
    @ObservedObject var model: AppModel
    @State private var asking: Show?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                LogoMark().frame(width: 30, height: 30)
                Text("BuzzMaster").font(.system(size: 17, weight: .bold))
            }
            .padding(.leading, 4)
            .padding(.bottom, 20)

            Button("Devices") { model.section = .devices }
                .buttonStyle(RowButtonStyle(selected: model.section == .devices))
                .fontWeight(.semibold)
            Button("Slides") { model.section = .slides }
                .buttonStyle(RowButtonStyle(selected: model.section == .slides))
                .fontWeight(.semibold)
            Button("+  New show") { model.newShow() }
                .buttonStyle(RowButtonStyle(selected: false, padding: rowPadding))
                .foregroundColor(.quiet)
                .disabled(model.isLive)

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(model.shows) { show in
                        let open = model.section == .slides && show.id == model.show.id
                        Button(show.title) { model.open(show.id) }
                            .buttonStyle(RowButtonStyle(selected: open, selectedFill: .white, radius: 7, padding: rowPadding))
                            .foregroundColor(open ? .ink : .quiet)
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(open ? Color.line : .clear))
                            .help(model.isLive && !open ? "Stop the live show first" : show.title)
                            .disabled(model.isLive && !open)
                            .contextMenu {
                                Button("Delete Show…") { asking = show }.disabled(model.isLive)
                            }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.side)
        .confirmationDialog(
            "Move “\(asking?.title ?? "")” to the Trash?",
            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
            presenting: asking
        ) { show in
            Button("Move to Trash", role: .destructive) { model.delete(show.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Your PDFs and images stay where they are.")
        }
    }

    private var rowPadding: EdgeInsets { EdgeInsets(top: 7, leading: 26, bottom: 7, trailing: 10) }
}

/// For now only the receiver box and the brightness; buzzers follow with the USB link.
struct DevicesView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            receiver
            Brightness(model: model)
        }
        .padding(50)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var receiver: some View {
        HStack(spacing: 40) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Receiver").font(.system(size: 17, weight: .bold))
                Text("Not connected").foregroundColor(.quiet)
            }
            .padding(.horizontal, 18)
            .frame(width: 210, height: 96, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.lineStrong, lineWidth: 2))
            Text("Buzzers will appear here once the USB link is built (step 6).")
                .foregroundColor(.quiet)
        }
    }
}

/// One brightness for the lights of all buzzers.
struct Brightness: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Buzzer brightness").font(.system(size: 15, weight: .bold))
            HStack(spacing: 12) {
                Slider(
                    value: Binding(get: { Double(model.brightness) }, set: { model.brightness = Int($0.rounded()) }),
                    in: Double(AppModel.brightnessAllowed.lowerBound)...Double(AppModel.brightnessAllowed.upperBound),
                    step: 5
                )
                .frame(width: 220)
                Text("\(model.brightness) %").monospacedDigit().frame(width: 50, alignment: .trailing)
            }
            Text("The same for all buzzers. Lower is easier on the battery.").hintStyle()
        }
        .frame(width: 320, alignment: .leading)
    }
}
