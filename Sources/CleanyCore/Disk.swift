import Foundation

public struct DiskUsage: Sendable, Equatable {
    public let name: String
    public let total: Int64
    public let free: Int64
    /// The read-only system and its startup files.
    public let macOS: Int64
    /// Memory that macOS has parked on disk.
    public let swap: Int64
    public var used: Int64 { max(0, total - free) }

    public static func current() -> DiskUsage? {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]
        guard let info = try? URL(filePath: "/").resourceValues(forKeys: keys),
              let total = info.volumeTotalCapacity,
              let free = info.volumeAvailableCapacityForImportantUsage else { return nil }
        return DiskUsage(
            name: info.volumeName ?? "Mac", total: Int64(total), free: free,
            macOS: volumeUsed("/") + volumeUsed("/System/Volumes/Preboot"),
            swap: volumeUsed("/System/Volumes/VM"))
    }

    private static func volumeUsed(_ path: String) -> Int64 {
        var request = attrlist()
        request.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        request.volattr = attrgroup_t(bitPattern: Int32(truncatingIfNeeded: Int64(ATTR_VOL_SPACEUSED)))
            | attrgroup_t(truncatingIfNeeded: Int64(ATTR_VOL_INFO))
        // Reply: a 4-byte length, then the 8-byte value, packed.
        var reply = [UInt8](repeating: 0, count: 32)
        guard getattrlist(path, &request, &reply, reply.count, 0) == 0 else { return 0 }
        return reply.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: Int64.self) }
    }
}

struct Measurement: Sendable {
    var bytes: Int64 = 0
    /// False when macOS refused to show part of it.
    var isComplete = true

    /// Space a file or folder takes on disk. Doesn't follow links or enter other disks.
    init(of url: URL) {
        guard let path = strdup(url.path) else { return }
        defer { free(path) }
        var paths: [UnsafeMutablePointer<CChar>?] = [path, nil]
        guard let walk = fts_open(&paths, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else {
            isComplete = false
            return
        }
        defer { fts_close(walk) }
        while let entry = fts_read(walk) {
            switch Int32(entry.pointee.fts_info) {
            case FTS_DP: continue // folders are counted on the way in
            case FTS_DNR, FTS_ERR, FTS_NS:
                // Files vanishing mid-scan are normal; anything else means no access.
                if entry.pointee.fts_errno != ENOENT { isComplete = false }
            default:
                if let info = entry.pointee.fts_statp { bytes += Int64(info.pointee.st_blocks) * 512 }
            }
        }
    }
}

enum Files {
    static func children(of folder: URL) -> [URL] {
        guard !isSymlink(folder),
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.map { folder.appending(path: $0, directoryHint: .notDirectory) }
    }

    static func isSymlink(_ url: URL) -> Bool { type(url) == .typeSymbolicLink }
    static func isFolder(_ url: URL) -> Bool { type(url) == .typeDirectory }

    private static func type(_ url: URL) -> FileAttributeType? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
    }

    /// Measures many items at once, using the available processor cores.
    static func measure(_ urls: [URL]) -> [Measurement] {
        let results = Results(count: urls.count)
        DispatchQueue.concurrentPerform(iterations: urls.count) { index in
            results.set(index, Measurement(of: urls[index]))
        }
        return results.values.compactMap { $0 }
    }

    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var values: [Measurement?]
        init(count: Int) { values = Array(repeating: nil, count: count) }
        func set(_ index: Int, _ value: Measurement) { lock.withLock { values[index] = value } }
    }
}
