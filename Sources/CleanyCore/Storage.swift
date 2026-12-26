import Foundation

/// The folders Cleany works from. Tests swap in stand-ins.
struct Places: Sendable {
    let home: URL
    let userCache: URL
    /// The top of the disk.
    let root: URL

    func url(_ base: JunkLocation.Base) -> URL { base == .home ? home : userCache }
}

public struct Storage: Sendable {
    let places: Places
    let personal: PersonalFiles
    private var home: URL { places.home }

    /// This Mac.
    public init() {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        confstr(_CS_DARWIN_USER_CACHE_DIR, &buffer, buffer.count)
        let cache = URL(filePath: String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self), directoryHint: .isDirectory).standardizedFileURL
        self.init(Places(home: FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL,
                         userCache: cache, root: URL(filePath: "/")))
    }

    /// A stand-in home folder, for tests and demos. Never looks at the real one.
    public init(testHome: URL) {
        let home = testHome.standardizedFileURL
        self.init(Places(home: home, userCache: home.appending(path: ".test/UserCache"),
                         root: home.appending(path: ".test/Root")))
    }

    private init(_ places: Places) {
        self.places = places
        personal = PersonalFiles(home: places.home, applications: places.root.appending(path: "Applications"))
    }

    /// Whether macOS lets Cleany read protected places such as Photos and Mail.
    public var hasFullDiskAccess: Bool {
        let path = home.appending(path: "Library/Application Support/com.apple.TCC/TCC.db").path
        guard let file = FileHandle(forReadingAtPath: path) else { return false }
        try? file.close()
        return true
    }

    // MARK: Looking (never changes anything)

    public func scanJunk(activity: Activity) -> [StorageItem] {
        var found: [(JunkLocation, URL)] = []
        for location in JunkLocation.all {
            found += location.candidates(in: places).filter { location.allows($0, in: places) }.map { (location, $0) }
        }
        // A cache inside another listed cache would be counted twice.
        let paths = Set(found.map(\.1.path))
        found.removeAll { entry in
            var parent = entry.1.deletingLastPathComponent()
            while parent.path.count > 1 {
                if paths.contains(parent.path) { return true }
                parent.deleteLastPathComponent()
            }
            return false
        }
        let sizes = Files.measure(found.map(\.1))
        return zip(found, sizes).compactMap { entry, size -> StorageItem? in
            // Folders macOS won't let us read fully are left out.
            guard size.isComplete, size.bytes > 0 else { return nil }
            let (location, url) = entry
            // Hundreds of near-empty folders here would only be noise.
            if location.base == .userCache, size.bytes < 1_000_000 { return nil }
            let (group, safety) = location.classify(url)
            let user = activity.user(of: url, owner: location.owner(of: url))
            return StorageItem(
                url: url, name: location.displayName(of: url), kind: .junk, group: group,
                status: user.map { .inUse(by: $0) } ?? (safety == .safe ? .safe : .review), bytes: size.bytes)
        }
        .sorted { $0.bytes > $1.bytes }
    }

    public func scan(_ kind: StorageKind, activity: Activity) -> [StorageItem] {
        personalItems(personal.candidates(kind), kind: kind, activity: activity) + scanPlaces(kind)
    }

    /// What's inside a folder.
    public func browse(_ folder: URL, kind: StorageKind, activity: Activity) -> [StorageItem] {
        let children = Files.children(of: folder)
        return kind.isPersonal
            ? personalItems(children, kind: kind, activity: activity)
            : lockedItems(children.map { ($0, $0.lastPathComponent) }, kind: kind)
    }

    /// The Trash, or nil if macOS won't show it.
    public func scanTrash() -> [StorageItem]? {
        guard hasFullDiskAccess else { return nil }
        let trash = home.appending(path: ".Trash")
        return lockedItems(Files.children(of: trash).map { ($0, $0.lastPathComponent) }, kind: .trash)
    }

    /// Storage that belongs to one purpose, so it isn't lumped into System Data. Look only.
    public func scanPlaces(_ kind: StorageKind) -> [StorageItem] {
        let library = home.appending(path: "Library")
        let shared = places.root.appending(path: "Library/Application Support")
        func root(_ path: String) -> URL { places.root.appending(path: path) }
        var found: [(URL, String)] = []
        switch kind {
        case .developer:
            found = [(library.appending(path: "Developer"), "Xcode and simulators"),
                     (root("Library/Developer"), "Shared Xcode files"),
                     (root("opt"), "Homebrew and other tools (/opt)"),
                     (root("usr/local"), "Command-line tools (/usr/local)")]
            // Simulators and Xcode's documentation are stored among Apple's own downloads.
            found += appleDownloads.filter(Self.isForDevelopers).map { url in
                (url, url.lastPathComponent.contains("Simulator") ? "Downloaded simulators" : "Xcode documentation")
            }
            found += Files.children(of: home).filter { Self.toolFolders.contains($0.lastPathComponent) }
                .map { ($0, $0.lastPathComponent) }
        case .musicCreation:
            found = [(root("Library/Audio"), "Sounds and plug-ins")]
                + Self.musicApps.map { (shared.appending(path: $0), $0) }
        case .shared:
            found = Files.children(of: root("Users"))
                .filter { $0.lastPathComponent != home.lastPathComponent && !$0.lastPathComponent.hasPrefix(".") }
                .map { ($0, $0.lastPathComponent) }
        case .mail where hasFullDiskAccess: found = [(library.appending(path: "Mail"), "Mail")]
        case .iCloud where hasFullDiskAccess: found = [(library.appending(path: "Mobile Documents"), "iCloud Drive")]
        case .macOS:
            found = appleDownloads.filter { !Self.isForDevelopers($0) }.map { ($0, $0.lastPathComponent) }
        case .applications:
            // Big suites keep most of their files outside the app itself.
            found = Files.children(of: shared)
                .filter { !JunkLocation.belongsToMacOS($0.lastPathComponent) }
                .filter { !Self.musicApps.contains($0.lastPathComponent) && !Self.appleShared.contains($0.lastPathComponent) }
                .map { ($0, "Shared files – \($0.lastPathComponent)") }
        default: break
        }
        return lockedItems(found, kind: kind)
    }

    private var appleDownloads: [URL] {
        Files.children(of: places.root.appending(path: "System/Library/AssetsV2"))
            .filter { $0.lastPathComponent != "downloadDir" }
    }

    private static func isForDevelopers(_ url: URL) -> Bool {
        ["Simulator", "DeveloperDocumentation"].contains { url.lastPathComponent.contains($0) }
    }

    private static let musicApps: Set<String> = ["GarageBand", "Logic"]
    private static let appleShared: Set<String> = ["Apple", "Script Editor", "BTServer", "CrashReporter", "livefsd", "iLifeMediaBrowser"]
    private static let toolFolders: Set<String> = [
        ".vscode", ".rustup", ".cargo", ".bun", ".pub-cache", ".gradle", ".m2", ".npm", ".cache", ".local", ".android",
        ".antigravity", ".antigravity-ide", ".cursor", ".nvm", ".pyenv", ".rbenv", ".docker", ".dotnet", ".go",
    ]

    /// The parts of System Data that can be named. `listed` is everything already shown elsewhere.
    public func scanSystemData(listed: [StorageItem]) -> [StorageItem] {
        let library = home.appending(path: "Library")
        let full = hasFullDiskAccess
        // Without full access, reading these would only make macOS ask one question after another.
        let readable: Set<String> = ["Caches", "Logs", "Android", "pnpm"]
        let elsewhere: Set<String> = ["Application Support", "Developer", "Mail", "Mobile Documents"]

        var found: [(URL, String)] = [
            (places.root.appending(path: "Library"), "Files shared by all apps"),
            (places.root.appending(path: "private/var"), "macOS working files"),
            (places.root.appending(path: "System/Library/AssetsV2/downloadDir"), "Apple downloads in progress"),
        ]
        for url in Files.children(of: library) where !elsewhere.contains(url.lastPathComponent) {
            if full || readable.contains(url.lastPathComponent) {
                found.append((url, "Library – \(url.lastPathComponent)"))
            }
        }
        for url in Files.children(of: library.appending(path: "Application Support")) {
            let name = url.lastPathComponent
            let isPrivate = JunkLocation.belongsToMacOS(name) || ["AddressBook", "CallHistoryDB"].contains(name)
            if full || !isPrivate { found.append((url, Self.appData + name)) }
        }
        for url in Files.children(of: home) {
            let name = url.lastPathComponent
            if name.hasPrefix("."), name != ".Trash", name != ".test", !Self.toolFolders.contains(name) {
                found.append((url, name))
            }
        }
        return Self.leavingOut(listed, from: lockedItems(found, kind: .systemData))
    }

    public static let appData = "App data – "

    /// Subtracts files already listed elsewhere, so nothing is counted twice.
    public static func leavingOut(_ listed: [StorageItem], from items: [StorageItem]) -> [StorageItem] {
        // The same folder can be written with or without "/private".
        func real(_ path: String) -> String { path.hasPrefix("/var/") ? "/private" + path : path }
        let listed = listed.compactMap { item in item.url.map { (real($0.path), item.bytes) } }
        return items.compactMap { item in
            guard let url = item.url else { return item }
            let folder = real(url.path) + "/"
            let bytes = item.bytes - listed.reduce(0) { $1.0.hasPrefix(folder) ? $0 + $1.1 : $0 }
            guard bytes > 0 else { return nil }
            return StorageItem(url: url, name: item.name, kind: item.kind, group: item.group, status: item.status,
                               bytes: bytes, isBrowsable: item.isBrowsable)
        }
        .sorted { $0.bytes > $1.bytes }
    }

    private func personalItems(_ urls: [URL], kind: StorageKind, activity: Activity) -> [StorageItem] {
        let urls = urls.filter { !Files.isSymlink($0) }
        // Opening the Photos library without permission makes macOS ask for it.
        let full = hasFullDiskAccess
        let hidden = Set(urls.filter { !full && PersonalFiles.library($0) == "Photos" })
        let measured = urls.filter { !hidden.contains($0) }
        let items = zip(measured, Files.measure(measured)).map { url, size in
            var status = personal.status(of: url, kind: kind, activity: activity)
            if !size.isComplete, status == .personal { status = .keep("macOS hides part of this") }
            return StorageItem(
                url: url, name: Self.title(url, kind), kind: kind, status: status, bytes: size.bytes,
                isBrowsable: kind != .applications && url.pathExtension.lowercased() != "app"
                    && PersonalFiles.library(url) == nil && Files.isFolder(url))
        }
        let locked = hidden.map {
            StorageItem(url: $0, name: Self.title($0, kind), kind: kind,
                        status: .keep("Needs Full Disk Access to measure"), bytes: 0)
        }
        return (items + locked).sorted { $0.bytes > $1.bytes }
    }

    private func lockedItems(_ places: [(URL, String)], kind: StorageKind) -> [StorageItem] {
        let places = places.filter { !Files.isSymlink($0.0) }
        let reason = kind == .trash ? "Empty the Trash in Finder" : "Used by macOS or your apps"
        return zip(places, Files.measure(places.map(\.0))).map { place, size in
            StorageItem(url: place.0, name: place.1, kind: kind, status: .keep(reason), bytes: size.bytes,
                        isBrowsable: Files.isFolder(place.0))
        }
        .filter { $0.bytes > 0 }
        .sorted { $0.bytes > $1.bytes }
    }

    private static func title(_ url: URL, _ kind: StorageKind) -> String {
        kind == .applications ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
    }

    // MARK: Removing

    /// Removes the given items, checking each one again first.
    /// Only junk can be deleted permanently; everything else goes to the Trash.
    public func remove(_ items: [StorageItem], mode: RemovalMode, activity: Activity) -> CleanResult {
        var result = CleanResult(mode: mode)
        for item in items {
            if let reason = refusal(item, mode: mode, activity: activity) {
                result.failures.append(.init(name: item.name, reason: reason))
                continue
            }
            guard let url = item.url else { continue }
            do {
                switch mode {
                case .trash: try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                case .permanent: try FileManager.default.removeItem(at: url)
                }
                result.bytes += item.bytes
                result.count += 1
            } catch {
                result.failures.append(.init(name: item.name, reason: error.localizedDescription))
            }
        }
        return result
    }

    private func refusal(_ item: StorageItem, mode: RemovalMode, activity: Activity) -> String? {
        guard let url = item.url else { return "Not a file" }
        if item.kind == .junk {
            guard let location = JunkLocation.all.first(where: { $0.allows(url, in: places) }) else {
                return "Outside the folders Cleany may clean"
            }
            return activity.user(of: url, owner: location.owner(of: url)).map { "In use by \($0)" }
        }
        guard item.kind.isPersonal else { return "Used by macOS or your apps" }
        guard mode == .trash else { return "Your own files can only go to the Trash" }
        switch personal.status(of: url, kind: item.kind, activity: activity) {
        case .inUse(let user): return "In use by \(user)"
        case .keep(let reason): return reason
        case .safe, .review, .personal: return nil
        }
    }
}

extension Array where Element == StorageItem {
    public var total: Int64 { reduce(0) { $0 + $1.bytes } }
}
