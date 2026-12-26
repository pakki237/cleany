import CleanyCore
import SwiftUI

struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            DiskPanel().frame(width: 260)
            Divider()
            Group {
                if let page = model.path.last {
                    DetailView(page: page).id(page)
                } else {
                    OverviewView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.canvas)
        .sheet(isPresented: Bindable(model).showsSupport) { SupportView() }
    }
}

private struct DiskPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let disk = model.disk {
                VStack(alignment: .leading, spacing: 2) {
                    Text(disk.name).foregroundStyle(.secondary)
                    Text("\(disk.free.asSize) free").font(.title.weight(.bold)).monospacedDigit()
                    Text("\(disk.used.asSize) of \(disk.total.asSize) used")
                        .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
                DiskTank(disk: disk, showsLabels: true)
            }
            Button { model.scan() } label: {
                HStack(spacing: 6) {
                    if model.isBusy {
                        ProgressView().controlSize(.small)
                        Text(model.isCleaning ? "Cleaning…" : "Measuring…")
                    } else {
                        Image(systemName: "arrow.clockwise")
                        Text("Scan Again")
                    }
                }
                .frame(height: 18)
            }
            .buttonStyle(TextButtonStyle())
            .disabled(model.isBusy)
            SupportButton()
        }
        .padding(20)
        .padding(.top, 24)
    }
}

private struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Storage").font(.largeTitle.weight(.bold))
                if let result = model.lastResult { ResultNote(result: result) }

                ReduceCard()

                Card {
                    let kinds = model.mainKinds
                    ForEach(kinds, id: \.self) { kind in
                        KindRow(kind: kind)
                        if kind != kinds.last { Divider().padding(.leading, 58) }
                    }
                }

                Card {
                    KindRow(kind: .systemData)
                    Divider().padding(.leading, 58)
                    KindRow(kind: .macOS)
                }

                if !model.hasFullAccess, !model.isBusy { Card { FullAccessRow() } }
            }
            .padding(28)
            .padding(.top, 12)
        }
    }
}

/// What Cleany is for: shrinking System Data.
private struct ReduceCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    KindIcon(kind: .junk, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.title2.weight(.bold)).monospacedDigit()
                        Text("Caches that apps can make again. Nothing essential is touched.")
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 18) {
                    CleanAllButton()
                    Button("Choose What to Clean") { model.open(.kind(.junk)) }
                        .disabled(model.isMeasuring(.junk) || model.items(.junk).isEmpty)
                    Button("More Ways to Save") { model.open(.kind(.systemData)) }
                        .disabled(model.isMeasuring(.systemData))
                }
                .buttonStyle(TextButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
        }
    }

    private var title: String {
        if model.isMeasuring(.junk) { return "Looking for caches…" }
        let safe = model.safeJunk.total
        return safe > 0 ? "Free up \(safe.asSize)" : "Your caches are clean"
    }
}

private struct KindRow: View {
    @Environment(AppModel.self) private var model
    let kind: StorageKind

    var body: some View {
        if kind == .macOS {
            content(opens: false)
        } else {
            Button { model.open(.kind(kind)) } label: { content(opens: true) }
                .buttonStyle(RowButtonStyle())
                .disabled(model.isMeasuring(kind))
        }
    }

    private func content(opens: Bool) -> some View {
        HStack(spacing: 14) {
            KindIcon(kind: kind)
            Text(kind.title)
            Spacer()
            if model.isMeasuring(kind) || model.isMeasuring(.junk) {
                ProgressView().controlSize(.small)
            } else {
                Text(model.bytes(kind).asSize).foregroundStyle(.secondary).monospacedDigit()
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .opacity(opens ? 1 : 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .help(kind.explanation)
    }
}
