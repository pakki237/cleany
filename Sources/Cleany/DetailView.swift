import AppKit
import CleanyCore
import SwiftUI

/// Everything inside one kind of storage, or inside a folder.
struct DetailView: View {
    @Environment(AppModel.self) private var model
    let page: AppModel.Page
    @State private var confirming = false

    var body: some View {
        let items = model.items(on: page)
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(items)
                    if let result = model.lastResult { ResultNote(result: result) }
                    if let items {
                        if page == .kind(.systemData) {
                            WaysToSave()
                            Text("What's inside").font(.title3.weight(.bold))
                        }
                        if items.isEmpty {
                            ContentUnavailableView("Nothing here", systemImage: page.kind.symbol)
                                .padding(.top, 60)
                        } else if page == .kind(.junk) {
                            junkGroups(items)
                        } else {
                            ItemList(items: items)
                        }
                    } else {
                        ProgressView("Measuring…").frame(maxWidth: .infinity).padding(.top, 80)
                    }
                }
                .padding(28)
                .padding(.top, 12)
            }
            if page.kind == .junk || page.kind.isPersonal { actionBar }
        }
    }

    private func header(_ items: [StorageItem]?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { model.back() } label: {
                Label(backTitle, systemImage: "chevron.left")
            }
            .buttonStyle(TextButtonStyle())

            HStack(spacing: 14) {
                KindIcon(kind: page.kind, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(page)).font(.title.weight(.bold)).lineLimit(1).truncationMode(.middle)
                    Text(subtitle(items)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            if case .kind(let kind) = page { Text(kind.explanation).foregroundStyle(.secondary) }
        }
    }

    private func title(_ page: AppModel.Page) -> String {
        switch page {
        case .kind(let kind): kind.title
        case .folder(let url, _): url.lastPathComponent
        }
    }

    private var backTitle: String { model.path.dropLast().last.map(title) ?? "Storage" }

    private func subtitle(_ items: [StorageItem]?) -> String {
        guard let items else { return "Measuring…" }
        let bytes = if case .kind(let kind) = page { model.bytes(kind) } else { items.total }
        return "\(bytes.asSize) in \(items.count.asItems)"
    }

    private func junkGroups(_ items: [StorageItem]) -> some View {
        ForEach(JunkGroup.allCases, id: \.self) { group in
            let part = items.filter { $0.group == group }
            if !part.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.title).font(.headline)
                        Text(part.total.asSize).foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        bulkButton(group, part)
                    }
                    Text(group.explanation).font(.callout).foregroundStyle(.secondary)
                    ItemList(items: part)
                }
            }
        }
    }

    /// "Check first" items are never ticked in bulk; each one is a deliberate choice.
    @ViewBuilder
    private func bulkButton(_ group: JunkGroup, _ items: [StorageItem]) -> some View {
        let safe = items.filter { $0.status == .safe }
        let anyOn = items.contains { $0.status.isRemovable && model.selection.contains($0.id) }
        if anyOn || !safe.isEmpty {
            Button(anyOn ? "Untick All" : "Tick Safe Ones") { model.setSelected(anyOn ? items : safe, !anyOn) }
                .buttonStyle(TextButtonStyle())
                .accessibilityLabel("\(anyOn ? "Untick all" : "Tick safe") \(group.title)")
        }
    }

    private var actionBar: some View {
        let selected = model.selected(on: page)
        return VStack(spacing: 0) {
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(selected.isEmpty ? "Nothing selected" : "\(selected.total.asSize) selected")
                        .fontWeight(.semibold).monospacedDigit()
                    if !selected.isEmpty {
                        Text(selected.count.asItems).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(page.kind == .junk ? "Clean…" : "Move to Trash…") { confirming = true }
                    .buttonStyle(MainButtonStyle())
                    .disabled(selected.isEmpty || model.isBusy)
            }
            .padding(.horizontal, 28)
            .frame(height: 64)
        }
        .confirmationDialog(
            "Remove \(selected.count.asItems) (\(selected.total.asSize))?", isPresented: $confirming
        ) {
            Button("Move to Trash") { model.remove(selected, mode: .trash) }
            if page.kind == .junk {
                Button("Delete Permanently", role: .destructive) { model.remove(selected, mode: .permanent) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(page.kind == .junk
                ? "Items in the Trash can be put back until you empty it. Deleting permanently frees the space now and can't be undone."
                : "These are your own files or apps. You can put them back until you empty the Trash. Anything stored in iCloud is removed from your other devices too.")
        }
    }
}

private struct ItemList: View {
    let items: [StorageItem]
    @State private var limit = 50

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Card {
                let shown = items.prefix(limit)
                ForEach(shown) { item in
                    ItemRow(item: item)
                    if item.id != shown.last?.id { Divider().padding(.leading, 86) }
                }
            }
            if items.count > limit {
                Button("Show \(min(50, items.count - limit)) More") { limit += 50 }.buttonStyle(TextButtonStyle())
            }
        }
    }
}

private struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: StorageItem

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if item.status.isRemovable {
                    Toggle(model.title(item), isOn: Binding(
                        get: { model.selection.contains(item.id) },
                        set: { model.setSelected([item], $0) }
                    ))
                    .toggleStyle(TickStyle())
                    .disabled(model.isBusy)
                } else {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 46, height: 52)

            if item.isBrowsable, let url = item.url {
                Button { model.open(.folder(url, item.kind)) } label: { details }
                    .buttonStyle(RowButtonStyle())
                    .help("Look inside")
            } else {
                details
            }
        }
        .contextMenu {
            if item.url != nil { Button("Show in Finder") { model.reveal(item) } }
        }
    }

    private var details: some View {
        HStack(spacing: 12) {
            icon.frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.title(item)).lineLimit(1).truncationMode(.middle)
                status.font(.callout).lineLimit(1)
            }
            Spacer(minLength: 12)
            Text(item.bytes > 0 ? item.bytes.asSize : "–").foregroundStyle(.secondary).monospacedDigit()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .opacity(item.isBrowsable ? 1 : 0)
        }
        .padding(.trailing, 14)
        .frame(height: 52)
    }

    @ViewBuilder
    private var icon: some View {
        if let url = model.owner(of: item) ?? item.url {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
        } else {
            KindIcon(kind: item.kind, size: 26)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch item.status {
        case .safe: Text("Safe to remove").foregroundStyle(.secondary)
        case .review: Text("Check first").foregroundStyle(.orange)
        case .inUse(let user):
            HStack(spacing: 5) {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text(user == item.name ? "Open now" : "In use by \(user)")
            }
            .foregroundStyle(.secondary)
        case .keep(let reason): Text(reason).foregroundStyle(.secondary)
        case .personal: EmptyView()
        }
    }
}
