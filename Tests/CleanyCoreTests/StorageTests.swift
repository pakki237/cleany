import Foundation
import Testing
@testable import CleanyCore

/// Every test works in a throwaway fake home folder.
final class StorageTests {
    let home: URL
    let storage: Storage
    let idle = Activity()

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: "cleany-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        storage = Storage(testHome: home)
    }

    deinit { try? FileManager.default.removeItem(at: home) }

    @discardableResult
    func make(_ path: String) throws -> URL {
        let file = home.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 20_000).write(to: file)
        return file
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: home.path + "/" + path) }

    func item(_ path: String, _ kind: StorageKind) -> StorageItem {
        StorageItem(url: URL(filePath: home.path + "/" + path), name: path, kind: kind, status: .safe, bytes: 1)
    }

    // MARK: Junk

    @Test func findsOnlyJunk() throws {
        for path in ["Library/Caches/com.acme.app/a", "Library/Caches/Mystery/a", "Library/Caches/Homebrew/a",
                     "Library/Caches/com.apple.Safari/a", "Library/Application Support/Chat/Cache/a",
                     "Library/Application Support/Chat/messages.db", ".npm/_cacache/a", ".npm/_npx/a",
                     ".cache/models/a", "Documents/essay.txt"] { try make(path) }

        let items = storage.scanJunk(activity: idle)
        #expect(Set(items.map(\.name)) == [
            "com.acme.app", "Mystery", "Homebrew", "Chat – Cache", ".npm – _cacache", "models",
        ])
        #expect(Set(items.filter { $0.status != .safe }.map(\.name)) == ["Mystery", "models"])
        #expect(items.allSatisfy { $0.bytes >= 20_000 })
    }

    @Test func removesOnlyWhatWasChosen() throws {
        for path in ["Library/Caches/com.acme.app/a", "Library/Caches/com.other.app/a",
                     "Library/Application Support/Chat/Cache/a",
                     "Library/Application Support/Chat/messages.db"] { try make(path) }

        let chosen = storage.scanJunk(activity: idle).filter { $0.name != "com.other.app" }
        let result = storage.remove(chosen, mode: .permanent, activity: idle)

        #expect(result.count == 2)
        #expect(result.failures.isEmpty)
        #expect(!exists("Library/Caches/com.acme.app"))
        #expect(!exists("Library/Application Support/Chat/Cache"))
        #expect(exists("Library/Caches/com.other.app/a"))
        #expect(exists("Library/Application Support/Chat/messages.db"))
    }

    @Test(arguments: [
        "Documents/essay.txt", "Library/Caches", "Library", "Library/Caches/../../Documents/essay.txt",
        "Library/Caches/com.apple.Safari", "Library/Caches/com.acme.app/a",
        "Library/Application Support/Chat", "Library/Application Support/Chat/messages.db", ".npm/_npx",
    ])
    func refusesAnythingThatIsNotJunk(path: String) throws {
        for file in ["Documents/essay.txt", "Library/Caches/com.apple.Safari/a", "Library/Caches/com.acme.app/a",
                     "Library/Application Support/Chat/messages.db", ".npm/_npx/a"] { try make(file) }
        let result = storage.remove([item(path, .junk)], mode: .permanent, activity: idle)
        #expect(result.count == 0)
        #expect(result.failures.count == 1)
        #expect(exists(path))
    }

    @Test func refusesLinks() throws {
        try make("Documents/essay.txt")
        try make("Library/Caches/com.acme.app/a")
        for link in ["Library/Caches/com.link.app", ".cache", "Downloads"] {
            try FileManager.default.createSymbolicLink(
                at: home.appending(path: link), withDestinationURL: home.appending(path: "Documents"))
        }
        #expect(storage.scanJunk(activity: idle).map(\.name) == ["com.acme.app"])
        #expect(storage.scan(.downloads, activity: idle).isEmpty)
        let junk = [item("Library/Caches/com.link.app", .junk), item(".cache/essay.txt", .junk)]
        #expect(storage.remove(junk, mode: .permanent, activity: idle).count == 0)
        #expect(storage.remove([item("Downloads/essay.txt", .downloads)], mode: .trash, activity: idle).count == 0)
        #expect(exists("Documents/essay.txt"))
    }

    @Test func hidesJunkItCannotRead() throws {
        try make("Library/Caches/com.locked.app/secret/a")
        let locked = home.appending(path: "Library/Caches/com.locked.app/secret").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }
        #expect(storage.scanJunk(activity: idle).isEmpty)
    }

    // MARK: In use

    @Test func leavesOpenAppsAlone() throws {
        for path in ["Library/Caches/com.acme.app/a", "Library/Caches/com.acme.app.ShipIt/a",
                     "Library/Caches/Google/a", "Library/Application Support/Chat/Cache/a"] { try make(path) }
        let busy = Activity(apps: [
            RunningApp(bundleID: "com.acme.app", name: "Acme"),
            RunningApp(bundleID: "com.google.Chrome", name: "Google Chrome"),
            RunningApp(bundleID: "io.example.thing", name: "Chat"),
        ])
        #expect(storage.scanJunk(activity: busy).filter { !$0.status.isRemovable }.count == 4)
        // Also refused if the app was opened after the scan.
        let stale = storage.scanJunk(activity: idle)
        #expect(storage.remove(stale, mode: .permanent, activity: busy).count == 0)
        #expect(exists("Library/Caches/Google/a"))
    }

    @Test func leavesOpenFilesAlone() throws {
        let open = try make("Documents/Work/deep/plan.txt")
        try make("Documents/Old/plan.txt")
        let cache = try make(".cache/tool/a")
        let busy = Activity(openFiles: [
            OpenFile(path: "/private" + open.path, process: "Editor"), OpenFile(path: cache.path, process: "node"),
        ])
        let found = Dictionary(uniqueKeysWithValues: storage.scan(.documents, activity: busy).map { ($0.name, $0.status) })
        #expect(found == ["Work": .inUse(by: "Editor"), "Old": .personal])
        #expect(storage.scanJunk(activity: busy).map(\.status) == [.inUse(by: "node")])
        #expect(storage.remove([item("Documents/Work", .documents)], mode: .trash, activity: busy).count == 0)
        #expect(exists("Documents/Work/deep/plan.txt"))
    }

    @Test func seesFilesThatAreReallyOpen() throws {
        let url = try make("Documents/Ünï/open.txt")
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let items = storage.scan(.documents, activity: Activity(openFiles: OpenFile.current()))
        guard case .inUse = items.first?.status else {
            Issue.record("expected in use, got \(String(describing: items.first))")
            return
        }
    }

    // MARK: Personal files

    @Test func sortsPersonalFilesIntoKinds() throws {
        for path in ["Documents/a", "Desktop/b", "Projects/c", "Downloads/d", "Pictures/e", "Movies/f", "Music/g",
                     ".test/Root/Applications/Tool.app/x", "Applications/Mine.app/x", "Documents/.hidden",
                     "Library/private"] { try make(path) }
        func names(_ kind: StorageKind) -> Set<String> { Set(storage.scan(kind, activity: idle).map(\.name)) }
        #expect(names(.documents) == ["a", "b", "Projects"])
        #expect(names(.downloads) == ["d"])
        #expect(names(.photos) == ["e"])
        #expect(names(.movies) == ["f"])
        #expect(names(.music) == ["g"])
        #expect(names(.applications) == ["Tool", "Mine"])
    }

    @Test(arguments: [
        ("Documents", StorageKind.documents), ("Library", .documents), ("Library/private", .documents),
        (".ssh/key", .documents), ("Documents/repo/.git", .documents), ("Documents/../Library/private", .documents),
        ("Pictures/Photos Library.photoslibrary", .photos),
        ("Pictures/Photos Library.photoslibrary/originals", .photos),
        ("Music/Music", .music), ("Documents/a", .applications), (".test/Root/Applications/Tool.app/x", .applications),
        ("Documents/a", .systemData), ("Documents/a", .trash),
    ])
    func protectsImportantThings(path: String, kind: StorageKind) throws {
        for file in ["Documents/a", "Library/private", ".ssh/key", "Documents/repo/.git/x",
                     "Pictures/Photos Library.photoslibrary/originals/x", "Music/Music/Music Library.musiclibrary/x",
                     ".test/Root/Applications/Tool.app/x"] { try make(file) }
        #expect(storage.remove([item(path, kind)], mode: .trash, activity: idle).count == 0)
        #expect(exists(path))
    }

    @Test func neverPermanentlyDeletesPersonalFiles() throws {
        try make("Documents/a")
        #expect(storage.remove([item("Documents/a", .documents)], mode: .permanent, activity: idle).count == 0)
        #expect(exists("Documents/a"))
    }

    @Test func systemDataLeavesOutJunkAndIsLocked() throws {
        try make("Library/Application Support/Chat/Cache/a")
        try make("Library/Application Support/Chat/messages.db")
        let junk = storage.scanJunk(activity: idle)
        let items = storage.scanSystemData(listed: junk)
        let chat = try #require(items.first { $0.name == "App data – Chat" })
        #expect(chat.bytes < 30_000)
        #expect(items.allSatisfy { !$0.status.isRemovable })
    }

    @Test func findsGraphicsAndHiddenCaches() throws {
        let big = Data(repeating: 1, count: 1_200_000)
        for path in [".test/UserCache/com.game.fun/a", ".test/UserCache/com.apple.metal/a",
                     ".test/UserCache/SomeDaemon/a"] { try big.write(to: try make(path)) }
        for path in [".test/UserCache/com.tiny.app/a", "Library/Application Support/Games/Zelda/shader-cache/a",
                     "Library/Application Support/Games/Zelda/saves/a",
                     "Library/Application Support/Arc/User Data/Default/GPUCache/a",
                     "Library/Application Support/Arc/User Data/Default/History",
                     "Library/Application Support/Caches/tool-updater/pending/a",
                     "Library/Application Support/Chat/Cache/GPUCache/a"] { try make(path) }

        let items = storage.scanJunk(activity: idle)
        #expect(Set(items.map(\.name)) == [
            "com.game.fun", "Games – Zelda – shader-cache", "Arc – Default – GPUCache", "tool-updater", "Chat – Cache",
        ])
        let result = storage.remove(items, mode: .permanent, activity: idle)
        #expect(result.count == 5)
        #expect(result.failures.isEmpty)
        #expect(exists("Library/Application Support/Games/Zelda/saves/a"))
        #expect(exists("Library/Application Support/Arc/User Data/Default/History"))
        #expect(exists(".test/UserCache/com.apple.metal/a"))
        #expect(exists(".test/UserCache/SomeDaemon/a"))
    }

    @Test func updaterCacheIsLockedWhileItsAppIsOpen() throws {
        try make("Library/Application Support/Caches/notion-updater/pending/a")
        let busy = Activity(apps: [RunningApp(bundleID: "notion.id", name: "Notion")])
        #expect(storage.scanJunk(activity: busy).map(\.status) == [.inUse(by: "Notion")])
    }

    @Test(arguments: [".test/UserCache/com.apple.metal", ".test/UserCache/SomeDaemon", ".test/UserCache",
                      "Library/Application Support/Games/Zelda/saves", "Library/Application Support/Games/Zelda"])
    func refusesNeighboursOfCaches(path: String) throws {
        try make(path + "/a")
        #expect(storage.remove([item(path, .junk)], mode: .permanent, activity: idle).count == 0)
        #expect(exists(path + "/a"))
    }

    @Test func sortsSharedFilesOutOfSystemData() throws {
        for path in ["Library/Audio/loops", "Library/Application Support/Logic/a", "Library/Application Support/Adobe/a",
                     "Library/Other/a", "opt/brew", "Users/Shared/a",
                     "System/Library/AssetsV2/com_apple_iOSSimulatorRuntime/a", "System/Library/AssetsV2/com_apple_Siri/a", "private/var/log"] { try make(".test/Root/" + path) }
        try make(".vscode/a")
        let kinds: [StorageKind] = [.developer, .musicCreation, .shared, .applications]
        let listed = kinds.flatMap { storage.scanPlaces($0) }
        #expect(Set(listed.map(\.name)) == ["Homebrew and other tools (/opt)", ".vscode", "Downloaded simulators", "Sounds and plug-ins",
                                            "Logic", "Shared", "Shared files – Adobe"])
        #expect(storage.scanPlaces(.macOS).map(\.name) == ["com_apple_Siri"])
        let system = storage.scanSystemData(listed: listed)
        #expect(Set(system.map(\.name)) == ["Files shared by all apps", "macOS working files"])
        #expect(system.allSatisfy { $0.bytes < 30_000 })
        #expect(storage.remove(listed + system, mode: .trash, activity: idle).count == 0)
    }

    @Test func readsTheDisk() throws {
        let disk = try #require(DiskUsage.current())
        #expect(disk.macOS > 1_000_000_000)
        #expect(disk.macOS < disk.used)
    }
}
