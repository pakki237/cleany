import Foundation

/// Decides which of the person's own files and apps may be moved to the Trash.
struct PersonalFiles: Sendable {
    let home: URL
    let applications: URL

    private static let standardFolders: Set<String> = [
        "Applications", "Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures", "Public",
    ]
    /// Libraries that must be managed in their own app.
    private static let libraries = ["photoslibrary": "Photos", "musiclibrary": "Music", "tvlibrary": "TV",
                                    "aplibrary": "Aperture", "imovielibrary": "iMovie", "fcpbundle": "Final Cut Pro"]

    /// Folders whose contents make up this kind of storage.
    func candidates(_ kind: StorageKind) -> [URL] {
        func inside(_ name: String) -> [URL] {
            Files.children(of: home.appending(path: name)).filter { !$0.lastPathComponent.hasPrefix(".") }
        }
        switch kind {
        case .applications:
            return Files.children(of: applications).filter { !$0.lastPathComponent.hasPrefix(".") }
                + inside("Applications")
        case .documents:
            let others = Files.children(of: home).filter {
                let name = $0.lastPathComponent
                return !name.hasPrefix(".") && !Self.standardFolders.contains(name)
            }
            return inside("Documents") + inside("Desktop") + inside("Public") + others
        case .downloads: return inside("Downloads")
        case .photos: return inside("Pictures")
        case .movies: return inside("Movies")
        case .music: return inside("Music")
        default: return []
        }
    }

    func status(of url: URL, kind: StorageKind, activity: Activity) -> ItemStatus {
        if let reason = keepReason(url, kind: kind) { return .keep(reason) }
        if let user = activity.user(of: url) { return .inUse(by: user) }
        return .personal
    }

    static func library(_ url: URL) -> String? { libraries[url.pathExtension.lowercased()] }

    /// Why this can't be removed, or nil if it may be.
    private func keepReason(_ url: URL, kind: StorageKind) -> String? {
        let outside = "Outside the folders Cleany may change"
        let parts = url.pathComponents
        guard kind.isPersonal, parts == url.standardizedFileURL.pathComponents else { return outside }
        if Files.isSymlink(url) { return "A shortcut to somewhere else" }
        // The real parent folder must be where it claims to be.
        let parent = url.deletingLastPathComponent()

        if kind == .applications {
            let allowed = [applications, home.appending(path: "Applications")]
            guard allowed.contains(where: { $0.pathComponents == parent.pathComponents }),
                  Self.isReal(parent) else { return outside }
            return url.lastPathComponent == "Utilities" ? "Part of macOS" : nil
        }

        guard parts.starts(with: home.pathComponents) else { return outside }
        let inside = Array(parts.dropFirst(home.pathComponents.count))
        guard let first = inside.first, first != "Library", first != "Applications",
              Self.isReal(parent, below: home) else { return outside }
        if Self.standardFolders.contains(first), inside.count < 2 { return "A standard Mac folder" }
        if inside.contains(where: { $0.hasPrefix(".") }) { return "A hidden file that a program relies on" }
        for folder in inside {
            if let app = Self.libraries[(folder as NSString).pathExtension.lowercased()] { return "Manage this in \(app)" }
        }
        if let app = Files.children(of: url).lazy.compactMap(Self.library).first { return "Holds your \(app) library" }
        return nil
    }

    /// No symbolic links along the way.
    private static func isReal(_ folder: URL, below base: URL = URL(filePath: "/")) -> Bool {
        let inside = folder.pathComponents.dropFirst(base.pathComponents.count)
        var current = base
        for part in inside {
            current.append(path: part, directoryHint: .notDirectory)
            if Files.isSymlink(current) { return false }
        }
        return true
    }
}
