import AppKit
import BuzzMasterCore
import SwiftUI

/// A window that never takes the keyboard, so keys always reach the main window.
final class BeamerWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Shows the current slide on the second display while live.
///
/// Not macOS full screen: that can black out or switch the other display. A borderless
/// window covers the display instead. With one display, the slides go into a normal window.
@MainActor
final class Beamer {
    private enum Place: Equatable {
        case display(CGRect)
        case window
    }

    private let model: AppModel
    private var window: BeamerWindow?
    private var place: Place?
    private var observer: NSObjectProtocol?

    init(model: AppModel) {
        self.model = model
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.arrange() }
        }
        arrange()
    }

    func close() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        window?.close()
        window = nil
    }

    /// Puts the slides onto a display that does not show the main window.
    private func arrange() {
        let home = model.window()?.screen ?? NSScreen.main
        let other = NSScreen.screens.first { $0 != home }
        let wanted = other.map { Place.display($0.frame) } ?? .window
        model.setBeamerNote(other == nil
            ? "Only one display found, so the slides are in a window. Connect a beamer to show them there."
            : nil)
        guard wanted != place || window == nil else { return }
        window?.close()
        place = wanted

        let new: BeamerWindow
        if let other {
            new = BeamerWindow(contentRect: other.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            new.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)  // above menu bar and Dock
            new.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
            new.hasShadow = false
            new.setFrame(other.frame, display: false)
        } else {
            new = BeamerWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 450),
                styleMask: [.titled, .resizable, .miniaturizable], backing: .buffered, defer: false
            )
            new.title = "BuzzMaster Beamer"
            new.contentAspectRatio = NSSize(width: 16, height: 9)
            new.center()
        }
        new.isReleasedWhenClosed = false
        new.backgroundColor = .black
        new.contentView = NSHostingView(rootView: BeamerView(model: model, renderer: model.beamerPictures))
        new.orderFront(nil)
        window = new
    }
}

/// Only the slide, on black.
struct BeamerView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var renderer: Renderer
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { space in
            let pixels = CGSize(width: space.size.width * scale, height: space.size.height * scale)
            ZStack {
                Color.black
                if let slide = model.currentSlide {
                    let _ = prepareNext(pixels)
                    switch renderer.picture(model.show.path(of: slide), page: slide.page, size: pixels) {
                    case .image(let image): Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit)
                    default: Color.clear
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    /// The next slide is drawn ahead, so it appears at once.
    private func prepareNext(_ pixels: CGSize) {
        guard let current = model.deck.current else { return }
        for index in [current + 1, current - 1] where model.deck.slides.indices.contains(index) {
            let slide = model.deck.slides[index]
            _ = renderer.picture(model.show.path(of: slide), page: slide.page, size: pixels)
        }
    }
}
