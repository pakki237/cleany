import AppKit
import CleanyCore
import Observation

@MainActor @Observable
final class AppModel {
    enum Page: Hashable {
        case kind(StorageKind)
        case folder(URL, StorageKind)

        var kind: StorageKind {
            switch self { case .kind(let kind), .folder(_, let kind): kind }
        }
    }

    var path: [Page] = []
    var selection: Set<String> = []
    var showsSupport = false
    private(set) var disk = DiskUsage.current()
    private(set) var hasFullAccess = false
    private(set) var isCleaning = false
    private(set) var pending: Set<StorageKind> = []
    private(set) var lastResult: CleanResult?

    private var found: [StorageKind: [StorageItem]] = [:]
    private var folders: [URL: [StorageItem]] = [:]
    private var owners: [String: URL] = [:]
    private var seenJunk: Set<String> = []
    private let storage: Storage

    init() {
        #if DEBUG
        // Lets a development build be tried on a fake home folder.
        if let home = ProcessInfo.processInfo.environment["CLEANY_HOME"] {
            storage = Storage(testHome: URL(filePath: home, directoryHint: .isDirectory))
        } else {
            storage = Storage()
        }
        #else
        storage = Storage()
        #endif
        scan()
    }

    var isBusy: Bool { isCleaning || !pending.isEmpty }

    // MARK: Contents

    func items(_ kind: StorageKind) -> [StorageItem] {
        guard kind == .systemData, let disk, pending.isEmpty else { return found[kind] ?? [] }
        let named = found[.systemData] ?? []
        let rest = bytes(.systemData) - named.total - disk.swap
        let hidden = hasFullAccess ? "Managed by macOS" : "Turn on Full Disk Access to see more of this"
        let unnamed = [
            StorageItem(url: nil, name: "Memory saved to disk", kind: .systemData,
                        status: .keep("Managed by macOS"), bytes: disk.swap),
            StorageItem(url: nil, name: "Storage Cleany can't see", kind: .systemData,
                        status: .keep(hidden), bytes: rest),
        ]
        return (named + unnamed.filter { $0.bytes > 0 }).sorted { $0.bytes > $1.bytes }
    }

    /// Items on a page, or nil while they are still being measured.
    func items(on page: Page) -> [StorageItem]? {
        switch page {
        case .kind(let kind): pending.contains(kind) && found[kind] == nil ? nil : items(kind)
        case .folder(let url, _): folders[url]
        }
    }

    func bytes(_ kind: StorageKind) -> Int64 {
        guard let disk else { return found[kind]?.total ?? 0 }
        switch kind {
        case .macOS: return disk.macOS + (found[.macOS]?.total ?? 0)
        // Whatever isn't explained by anything else, as in System Settings.
        case .systemData:
            let others = StorageKind.allCases.filter { $0 != .systemData }
            return max(0, disk.used - others.reduce(0) { $0 + bytes($1) })
        default: return found[kind]?.total ?? 0
        }
    }

    func isMeasuring(_ kind: StorageKind) -> Bool {
        kind == .systemData ? !pending.isEmpty : pending.contains(kind)
    }

    /// Everything except junk, macOS and System Data, largest first.
    var mainKinds: [StorageKind] {
        StorageKind.allCases
            .filter { ![.junk, .macOS, .systemData].contains($0) && ($0.isPersonal || bytes($0) > 0) }
            .sorted { bytes($0) > bytes($1) }
    }

    /// Safe caches that are only being kept because their app is open.
    var busyJunk: [StorageItem] {
        items(.junk).filter { if case .inUse = $0.status { true } else { false } }
    }
    var uncertainJunk: [StorageItem] { items(.junk).filter { $0.status == .review } }

    /// Large files that app suites such as Adobe's leave outside their apps.
    var largeSharedFiles: [StorageItem] {
        items(.applications).filter { $0.name.hasPrefix("Shared files") && $0.bytes > 1_000_000_000 }
    }
    var largeAppData: [StorageItem] {
        items(.systemData).filter { $0.name.hasPrefix(Storage.appData) && $0.bytes > 1_000_000_000 }
    }

    var safeJunk: [StorageItem] { items(.junk).filter { $0.status == .safe } }

    func selected(on page: Page) -> [StorageItem] {
        (items(on: page) ?? []).filter { $0.status.isRemovable && selection.contains($0.id) }
    }

    /// The app a cache belongs to, when it's installed.
    func owner(of item: StorageItem) -> URL? { owners[item.id] }

    func title(_ item: StorageItem) -> String {
        owner(of: item)?.deletingPathExtension().lastPathComponent ?? item.name
    }

    // MARK: Actions

    func open(_ page: Page) {
        lastResult = nil
        path.append(page)
        if case .folder(let url, let kind) = page { Task { await load(url, kind) } }
    }

    func back() {
        lastResult = nil
        _ = path.popLast()
    }

    func scan() {
        guard !isBusy else { return }
        lastResult = nil
        let kinds = Set(StorageKind.allCases)
        pending = kinds
        Task { await measure(kinds) }
    }

    func setSelected(_ items: [StorageItem], _ on: Bool) {
        let ids = items.filter(\.status.isRemovable).map(\.id)
        if on { selection.formUnion(ids) } else { selection.subtract(ids) }
    }

    func remove(_ items: [StorageItem], mode: RemovalMode) {
        guard !isBusy, !items.isEmpty else { return }
        isCleaning = true
        lastResult = nil
        let (storage, apps) = (storage, runningApps)
        Task {
            // Look again at what's open, right before removing anything.
            let result = await Task.detached {
                storage.remove(items, mode: mode, activity: Activity(apps: apps, openFiles: OpenFile.current()))
            }.value
            var changed = Set(items.map(\.kind))
            if found[.trash] != nil { changed.insert(.trash) }
            pending = changed
            await measure(changed)
            if case .folder(let url, let kind)? = path.last { await load(url, kind) }
            isCleaning = false
            lastResult = result
        }
    }

    func reveal(_ item: StorageItem) {
        if let url = item.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    func openTrash() {
        NSWorkspace.shared.open(URL(filePath: NSHomeDirectory()).appending(path: ".Trash"))
    }

    func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    // MARK: Measuring

    private func measure(_ kinds: Set<StorageKind>) async {
        let (storage, apps) = (storage, runningApps)
        hasFullAccess = storage.hasFullDiskAccess
        disk = DiskUsage.current()
        let activity = await Task.detached(priority: .userInitiated) {
            Activity(apps: apps, openFiles: OpenFile.current())
        }.value

        // One kind at a time: each already uses every core.
        for kind in StorageKind.allCases where kinds.contains(kind) {
            let listed = found.filter { $0.key != .systemData }.flatMap(\.value)
            let items = await Task.detached(priority: .userInitiated) { () -> [StorageItem]? in
                switch kind {
                case .junk: storage.scanJunk(activity: activity)
                case .trash: storage.scanTrash()
                case .systemData: storage.scanSystemData(listed: listed)
                case .developer: Storage.leavingOut(listed, from: storage.scanPlaces(kind))
                default: storage.scan(kind, activity: activity)
                }
            }.value
            found[kind] = items
            if kind == .junk, let items { noteJunk(items) }
            pending.remove(kind)
        }
        disk = DiskUsage.current()
    }

    private func noteJunk(_ items: [StorageItem]) {
        // Keep the person's own ticks; only pre-tick safe junk they haven't seen yet.
        selection.formUnion(items.filter { $0.status == .safe && !seenJunk.contains($0.id) }.map(\.id))
        seenJunk.formUnion(items.map(\.id))
        for item in items where item.group == .appCaches || item.group == .graphics {
            owners[item.id] = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.name)
        }
    }

    private func load(_ folder: URL, _ kind: StorageKind) async {
        let (storage, apps) = (storage, runningApps)
        folders[folder] = await Task.detached(priority: .userInitiated) {
            storage.browse(folder, kind: kind, activity: Activity(apps: apps, openFiles: OpenFile.current()))
        }.value
    }

    private var runningApps: [RunningApp] {
        NSWorkspace.shared.runningApplications.map {
            RunningApp(bundleID: $0.bundleIdentifier ?? "", name: $0.localizedName ?? "", path: $0.bundleURL?.path)
        }
    }
}
