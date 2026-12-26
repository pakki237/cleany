import AppKit
import CleanyCore
import SwiftUI

struct MainButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.vertical, 9)
            .padding(.horizontal, 18)
            .foregroundStyle(isEnabled ? Theme.inkReversed : Color.secondary)
            .background(isEnabled ? Theme.ink : Theme.free, in: .capsule)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(.capsule)
    }
}

struct TextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(isEnabled ? Theme.ink : Color.secondary)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}

/// A whole row that behaves as a button and lights up under the pointer.
struct RowButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .background(Theme.ink.opacity(configuration.isPressed ? 0.1 : hovering ? 0.05 : 0))
            .onHover { hovering = $0 }
    }
}

/// Round tick like the ones on iPhone.
struct TickStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                .symbolRenderingMode(.palette)
                .foregroundStyle(configuration.isOn ? Theme.inkReversed : Color.secondary, Theme.ink)
                .font(.system(size: 18))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct KindIcon: View {
    let kind: StorageKind
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(kind == .photos ? Color.black : Color.white)
            .frame(width: size, height: size)
            .background(kind.color.gradient, in: .rect(cornerRadius: size * 0.24))
            .accessibilityHidden(true)
    }
}

/// Asks first, then cleans every cache that is safe to remove.
struct CleanAllButton: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        let caches = model.safeJunk
        Button("Clean All Caches") { confirming = true }
            .buttonStyle(MainButtonStyle())
            .disabled(model.isBusy || caches.isEmpty)
            .confirmationDialog("Clean \(caches.total.asSize) of caches?", isPresented: $confirming) {
                Button("Delete Now and Free Space", role: .destructive) { model.remove(caches, mode: .permanent) }
                Button("Move to Trash") { model.remove(caches, mode: .trash) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Apps make these files again when they need them. Your documents, logins and saved games aren't touched, and open apps are skipped. Deleting now can't be undone.")
            }
    }
}

/// A rounded group of rows, as in Settings.
struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Theme.card)
            .clipShape(.rect(cornerRadius: 12))
    }
}

/// The disk as a tank. Each kind of storage fills it with its own colour.
struct DiskTank: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let disk: DiskUsage
    var showsLabels = false

    private struct Segment: Identifiable {
        let kind: StorageKind
        let height: CGFloat
        var id: StorageKind { kind }
    }

    var body: some View {
        GeometryReader { geo in
            let segments = segments(in: geo.size.height)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ForEach(segments) { segment in
                        segment.kind.color
                            .frame(height: max(1, segment.height - 1.5))
                            .padding(.top, 1.5)
                            .help("\(segment.kind.title): \(model.bytes(segment.kind).asSize)")
                    }
                }
                .background(Theme.free)
                .clipShape(.rect(cornerRadius: showsLabels ? 18 : 10))

                if showsLabels {
                    VStack(alignment: .leading, spacing: 0) {
                        label("Free", disk.free).frame(maxHeight: .infinity)
                        ForEach(segments) { segment in
                            Group {
                                if segment.height >= 32 { label(segment.kind.title, model.bytes(segment.kind)) }
                            }
                            .frame(height: segment.height)
                        }
                    }
                    .frame(width: 104, alignment: .leading)
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: segments.map(\.height))
        }
        .accessibilityElement()
        .accessibilityLabel("Disk")
        .accessibilityValue("\(disk.used.asSize) used, \(disk.free.asSize) free of \(disk.total.asSize)")
    }

    private func label(_ title: String, _ bytes: Int64) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(bytes.asSize).font(.callout.weight(.semibold)).monospacedDigit()
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func segments(in height: CGFloat) -> [Segment] {
        let scale = height / Double(max(disk.total, 1))
        let kinds = [.junk] + model.mainKinds.reversed() + [.systemData, .macOS]
        return kinds.compactMap { kind in
            let bytes = model.bytes(kind)
            // Kept visible even when it is a sliver of the whole disk.
            return bytes > 0 ? Segment(kind: kind, height: max(3.5, Double(bytes) * scale)) : nil
        }
    }
}

struct ResultNote: View {
    @Environment(AppModel.self) private var model
    let result: CleanResult

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: result.count > 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(result.count > 0 ? .green : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(result.headline).fontWeight(.semibold)
                if let detail = result.detail {
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if result.count > 0 { SupportButton(title: "Enjoying Cleany? Buy me a coffee").font(.callout).padding(.top, 4) }
            }
            Spacer(minLength: 0)
            if result.count > 0, result.mode == .trash {
                Button("Open Trash") { model.openTrash() }.buttonStyle(TextButtonStyle())
            }
        }
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 12))
    }
}
