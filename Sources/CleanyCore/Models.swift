import Foundation

public enum StorageKind: String, CaseIterable, Sendable, Hashable {
    // System Data comes last because it is whatever the others don't cover.
    case junk, applications, documents, downloads, photos, movies, music
    case developer, musicCreation, mail, iCloud, shared, trash, macOS, systemData

    /// The person's own things. Cleany only ever moves these to the Trash.
    public var isPersonal: Bool {
        switch self {
        case .applications, .documents, .downloads, .photos, .movies, .music: true
        default: false
        }
    }
}

public enum JunkGroup: String, CaseIterable, Sendable {
    case appCaches, graphics, webCaches, developer, logs
}

enum Safety: Sendable { case safe, review }

public enum ItemStatus: Sendable, Equatable {
    /// Junk that is rebuilt automatically. Ticked by default.
    case safe
    /// Probably junk, but the person should look first.
    case review
    /// The person's own file or app. Their decision, never ticked for them.
    case personal
    /// Open right now, so it can't be removed.
    case inUse(by: String)
    /// Must stay, with the reason.
    case keep(String)

    public var isRemovable: Bool {
        switch self {
        case .safe, .review, .personal: true
        case .inUse, .keep: false
        }
    }
}

public struct StorageItem: Identifiable, Sendable, Equatable {
    public let url: URL?
    public let name: String
    public let kind: StorageKind
    public var group: JunkGroup? = nil
    public let status: ItemStatus
    public let bytes: Int64
    public var isBrowsable = false

    public var id: String { url?.path ?? "\(kind.rawValue):\(name)" }

    public init(url: URL?, name: String, kind: StorageKind, group: JunkGroup? = nil,
                status: ItemStatus, bytes: Int64, isBrowsable: Bool = false) {
        self.url = url
        self.name = name
        self.kind = kind
        self.group = group
        self.status = status
        self.bytes = bytes
        self.isBrowsable = isBrowsable
    }
}

public enum RemovalMode: Sendable { case trash, permanent }

public struct CleanResult: Sendable {
    public struct Failure: Sendable {
        public let name: String
        public let reason: String
    }
    public var bytes: Int64 = 0
    public var count = 0
    public var failures: [Failure] = []
    public let mode: RemovalMode
}
