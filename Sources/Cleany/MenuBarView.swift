import AppKit
import CleanyCore
import SwiftUI

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let ready = model.safeJunk
        VStack(alignment: .leading, spacing: 14) {
            if let disk = model.disk {
                HStack(spacing: 14) {
                    DiskTank(disk: disk).frame(width: 40, height: 80)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(disk.free.asSize) free").font(.title2.weight(.bold)).monospacedDigit()
                        Text(status(ready)).foregroundStyle(.secondary)
                    }
                }
            }
            if let result = model.lastResult { ResultNote(result: result) }
            Button { model.remove(ready, mode: .trash) } label: {
                Text("Move \(ready.total.asSize) to Trash").frame(maxWidth: .infinity)
            }
            .buttonStyle(MainButtonStyle())
            .disabled(model.isBusy || ready.isEmpty)
            .help("Moves only caches that are safe to remove.")
            HStack(spacing: 16) {
                Button("Open Cleany") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                Button("Scan Again") { model.scan() }.disabled(model.isBusy)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(TextButtonStyle())
            SupportButton()
        }
        .padding(16)
        .frame(width: 320)
        .background(Theme.canvas)
    }

    private func status(_ ready: [StorageItem]) -> String {
        if model.isCleaning { return "Cleaning…" }
        if model.isMeasuring(.junk) { return "Looking for caches…" }
        return ready.isEmpty ? "Your caches are clean" : "\(ready.total.asSize) safe to clean"
    }
}
