import SwiftUI

@main
struct CleanyApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Cleany", id: "main") {
            MainView()
                .environment(model)
                .frame(minWidth: 820, minHeight: 580)
        }
        .defaultSize(width: 980, height: 700)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Back") { model.back() }
                    .keyboardShortcut("[")
                    .disabled(model.path.isEmpty)
                Button("Scan Again") { model.scan() }
                    .keyboardShortcut("r")
                    .disabled(model.isBusy)
            }
        }

        MenuBarExtra {
            MenuBarView().environment(model)
        } label: {
            Image(systemName: "sparkles").accessibilityLabel("Cleany")
        }
        .menuBarExtraStyle(.window)
    }
}
