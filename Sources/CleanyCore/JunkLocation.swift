import Foundation

/// A place Cleany is allowed to clean. The same definition is used to find items
/// and to re-check them right before removal, so nothing outside can be deleted.
struct JunkLocation: Sendable {
    enum Shape: Sendable {
        /// Every direct child of the root is an item.
        case children
        /// Only these exact names directly inside the root.
        case named(Set<String>)
        /// Only these exact names, this many folders below the root.
        case namedAtDepth(Int, Set<String>)
    }

    enum Base: Sendable {
        case home
        /// The hidden folder where macOS gives each person's apps a cache.
        case userCache
    }

    var base = Base.home
    let root: String // relative to the base folder
    let shape: Shape
    let category: JunkGroup
    let safety: Safety
    /// Set when the folder names don't reveal which app they belong to.
    var owner: String? = nil

    static let all: [JunkLocation] = [
        .init(root: "Library/Caches", shape: .children, category: .appCaches, safety: .safe),
        .init(root: "Library/Application Support",
              shape: .namedAtDepth(2, graphicsNames.union(["Cache", "Code Cache", "CachedData", "CachedExtensionVSIXs"])),
              category: .webCaches, safety: .safe),
        .init(root: "Library/Application Support", shape: .namedAtDepth(3, graphicsNames),
              category: .webCaches, safety: .safe),
        .init(root: "Library/Application Support", shape: .namedAtDepth(4, graphicsNames),
              category: .webCaches, safety: .safe),
        // Updates that apps have already downloaded.
        .init(root: "Library/Application Support/Caches", shape: .children, category: .webCaches, safety: .safe),
        .init(base: .userCache, root: "", shape: .children, category: .graphics, safety: .safe),
        .init(root: "Library/Logs", shape: .children, category: .logs, safety: .safe),
        .init(root: "Library/Developer/Xcode/DerivedData", shape: .children,
              category: .developer, safety: .safe, owner: "com.apple.dt.Xcode"),
        .init(root: "Library/Developer/Xcode/iOS DeviceSupport", shape: .children,
              category: .developer, safety: .review, owner: "com.apple.dt.Xcode"),
        .init(root: "Library/Developer/CoreSimulator", shape: .named(["Caches"]),
              category: .developer, safety: .safe, owner: "com.apple.iphonesimulator"),
        .init(root: ".npm", shape: .named(["_cacache", "_logs"]), category: .developer, safety: .safe),
        .init(root: ".cache", shape: .children, category: .developer, safety: .review),
    ]

    /// Folders that browsers, games and apps fill with prepared graphics or parts they can fetch again.
    private static let graphicsNames: Set<String> = [
        "GPUCache", "ShaderCache", "GrShaderCache", "GraphiteDawnCache", "DawnCache", "DawnGraphiteCache",
        "DawnWebGPUCache", "MetalCache", "shader-cache", "component_crx_cache",
    ]

    /// Caches of command-line tools that live next to normal app caches.
    private static let toolCaches: Set<String> = [
        "homebrew", "pip", "yarn", "go-build", "node-gyp", "typescript", "cocoapods", "org.swift.swiftpm",
    ]

    /// macOS's own folders that don't carry the com.apple prefix.
    private static let systemNames: Set<String> = [
        "cloudkit", "familycircle", "familycircled", "geoservices", "passkit", "animoji",
        "askpermissiond", "gamekit", "icloudmailagent", "knowledge-agent", "metadata",
    ]

    static func belongsToMacOS(_ name: String) -> Bool {
        let key = name.lowercased()
        return key.hasPrefix(".") || key.hasPrefix("com.apple.") || key.hasPrefix("group.com.apple.")
            || systemNames.contains(key)
    }

    func candidates(in places: Places) -> [URL] {
        let base = places.url(base)
        let rootURL = root.isEmpty ? base : base.appending(path: root, directoryHint: .isDirectory)
        let children = Files.children(of: rootURL)
        switch shape {
        case .children:
            return base == places.userCache ? children.filter { Self.isAppCache($0.lastPathComponent) } : children
        case .named(let names):
            return children.filter { names.contains($0.lastPathComponent) }
        case .namedAtDepth(let depth, let names):
            var level = children
            for _ in 1..<depth {
                level = level.filter { !Self.belongsToMacOS($0.lastPathComponent) }.flatMap(Files.children)
            }
            return level.filter { names.contains($0.lastPathComponent) }
        }
    }

    /// True only if `url` is exactly the kind of item this location describes,
    /// with no symbolic link redirecting it somewhere else.
    func allows(_ url: URL, in places: Places) -> Bool {
        let base = places.url(base)
        let homeParts = base.standardizedFileURL.pathComponents
        let parts = url.standardizedFileURL.pathComponents
        guard parts == url.pathComponents, parts.starts(with: homeParts) else { return false }

        let rootParts = root.split(separator: "/").map(String.init)
        let relative = Array(parts.dropFirst(homeParts.count))
        guard relative.starts(with: rootParts) else { return false }
        let inside = Array(relative.dropFirst(rootParts.count))
        guard let first = inside.first, let last = inside.last,
              !inside.contains(where: Self.belongsToMacOS) else { return false }

        switch shape {
        case .children:
            guard inside.count == 1, self.base == .home || Self.isAppCache(first) else { return false }
        case .named(let names): guard inside.count == 1, names.contains(first) else { return false }
        case .namedAtDepth(let depth, let names):
            guard inside.count == depth, names.contains(last) else { return false }
        }

        // Compare the real parent folder with where it is supposed to be.
        let realParent = url.deletingLastPathComponent().resolvingSymlinksInPath().pathComponents
        let expected = base.resolvingSymlinksInPath().pathComponents + relative.dropLast()
        guard realParent == expected else { return false }
        return !Files.isSymlink(url)
    }

    func owner(of url: URL) -> String {
        if let owner { return owner }
        if case .namedAtDepth(let depth, _) = shape { return url.pathComponents.suffix(depth).first ?? "" }
        let name = url.lastPathComponent
        return name.hasSuffix("-updater") ? String(name.dropLast("-updater".count)) : name
    }

    /// An app's own folder, or one of the known tools that share the same place.
    private static func isAppCache(_ name: String) -> Bool {
        !belongsToMacOS(name) && (name.split(separator: ".").count >= 3 || ["clang", "d3dm"].contains(name))
    }

    func displayName(of url: URL) -> String {
        switch shape {
        case .namedAtDepth(let depth, _):
            // The folder just above tells browser profiles apart.
            ([owner(of: url)] + url.pathComponents.suffix(depth > 2 ? 2 : 1)).joined(separator: " – ")
        case .named: "\(root.split(separator: "/").last ?? "") – \(url.lastPathComponent)"
        case .children: url.lastPathComponent
        }
    }

    func classify(_ url: URL) -> (JunkGroup, Safety) {
        guard root == "Library/Caches" else { return (category, safety) }
        let name = url.lastPathComponent.lowercased()
        if Self.toolCaches.contains(name) { return (.developer, .safe) }
        // "com.company.app" is clearly an app's cache. Anything else is less certain.
        return (.appCaches, name.split(separator: ".").count >= 3 ? .safe : .review)
    }
}
