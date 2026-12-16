import BuzzMasterCore
import SwiftUI

@main
struct BuzzMasterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var start = Start()

    var body: some Scene {
        Window("BuzzMaster", id: "main") {
            Group {
                if let model = start.model {
                    ContentView(model: model)
                } else {
                    Text("BuzzMaster cannot open its folder.\n\(start.problem)")
                        .padding(40)
                }
            }
            .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1200, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Show") { start.model?.newShow() }
                    .keyboardShortcut("n")
            }
        }
    }
}

@MainActor
final class Start: ObservableObject {
    private(set) var model: AppModel?
    private(set) var problem = ""

    init() {
        do {
            model = try AppModel(data: AppModel.standardFolder())
        } catch {
            problem = error.localizedDescription
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
