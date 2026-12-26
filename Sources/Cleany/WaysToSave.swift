import CleanyCore
import SwiftUI

/// Safe steps for shrinking System Data. Only the ones that apply to this Mac are shown.
struct WaysToSave: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let ways = ways
        VStack(alignment: .leading, spacing: 10) {
            Text("Ways to make it smaller").font(.title3.weight(.bold))
            Card {
                ForEach(ways.indices, id: \.self) { index in
                    if index > 0 { Divider().padding(.leading, 58) }
                    ways[index]
                }
                if !model.hasFullAccess {
                    if !ways.isEmpty { Divider().padding(.leading, 58) }
                    FullAccessRow()
                }
            }
        }
    }

    private var ways: [WayRow] {
        var ways: [WayRow] = []
        if !model.safeJunk.isEmpty {
            ways.append(WayRow(
                symbol: "sparkles", title: "Clean all caches", bytes: model.safeJunk.total,
                detail: "Safe. Apps make these again when they need them.", action: .cleanAll))
        }
        let busy = model.busyJunk
        if !busy.isEmpty {
            ways.append(WayRow(
                symbol: "xmark.app.fill", title: "Quit open apps, then scan again", bytes: busy.total,
                detail: "These caches are in use, so they're locked: \(names(busy.compactMap(user))).",
                action: .button("Scan Again") { model.scan() }))
        }
        if !model.uncertainJunk.isEmpty {
            ways.append(WayRow(
                symbol: "questionmark.folder.fill", title: "Look through uncertain caches",
                bytes: model.uncertainJunk.total,
                detail: "Probably safe, but have a look inside before you remove them.",
                action: .button("Review") { model.open(.kind(.junk)) }))
        }
        if let trash = trashBytes {
            ways.append(WayRow(
                symbol: "trash.fill", title: "Empty the Trash", bytes: trash,
                detail: "Files in the Trash still take up space until you empty it.",
                action: .button("Open Trash") { model.openTrash() }))
        }
        if let swap = model.disk?.swap, swap > 1_000_000_000 {
            ways.append(WayRow(
                symbol: "power", title: "Restart your Mac", bytes: swap,
                detail: "macOS saved some memory to disk. Restarting clears it, along with old temporary files.",
                action: .none))
        }
        for files in model.largeSharedFiles {
            let owner = files.name.replacingOccurrences(of: "Shared files – ", with: "")
            ways.append(WayRow(
                symbol: "square.stack.3d.up.fill", title: "Uninstall old \(owner) versions", bytes: files.bytes,
                detail: "Use \(owner)'s own uninstaller for anything you don't use, so nothing breaks.",
                action: .button("Show in Finder") { model.reveal(files) }))
        }
        let data = model.largeAppData
        if !data.isEmpty {
            ways.append(WayRow(
                symbol: "tray.full.fill", title: "Tidy up inside large apps", bytes: data.total,
                detail: "This is real data, such as game worlds and profiles, so remove it inside the app: "
                    + names(data.map { $0.name.replacingOccurrences(of: Storage.appData, with: "") }) + ".",
                action: .none))
        }
        return ways
    }

    /// Nil when the Trash is known to be empty; zero when macOS won't say.
    private var trashBytes: Int64? {
        guard model.hasFullAccess else { return 0 }
        let bytes = model.bytes(.trash)
        return bytes > 0 ? bytes : nil
    }

    private func user(_ item: StorageItem) -> String? {
        if case .inUse(let user) = item.status { user } else { nil }
    }

    /// Up to four names, without repeats.
    private func names(_ all: [String]) -> String {
        var seen: [String] = []
        for name in all where !seen.contains(name) { seen.append(name) }
        let more = seen.count > 4 ? ["\(seen.count - 4) more"] : []
        return (seen.prefix(4) + more).formatted(.list(type: .and).locale(Locale(identifier: "en")))
    }
}

private struct WayRow: View {
    enum Action {
        case none, cleanAll
        case button(String, () -> Void)
    }

    let symbol: String
    let title: String
    let bytes: Int64
    let detail: String
    let action: Action

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(title).fontWeight(.medium)
                    if bytes > 0 { Text(bytes.asSize).foregroundStyle(.secondary).monospacedDigit() }
                }
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            switch action {
            case .none: EmptyView()
            case .cleanAll: CleanAllButton()
            case .button(let label, let run): Button(label, action: run).buttonStyle(TextButtonStyle())
            }
        }
        .padding(14)
    }
}

/// Explains what Cleany can't see yet, and where to allow it.
struct FullAccessRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        WayRow(symbol: "lock.fill", title: "Let Cleany see everything", bytes: 0,
               detail: "Your Photos library, Mail, Trash and some app data count as System Data until you turn on Full Disk Access for Cleany.",
               action: .button("Open Settings") { model.openPrivacySettings() })
    }
}
