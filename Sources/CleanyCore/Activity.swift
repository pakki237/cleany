import Foundation

public struct RunningApp: Sendable {
    public let bundleID: String
    public let name: String
    public let path: String?

    public init(bundleID: String, name: String, path: String? = nil) {
        self.bundleID = bundleID
        self.name = name
        self.path = path
    }

    /// Whether a folder called `owner` appears to belong to this app.
    /// Errs towards "yes": a false match only means a folder is left alone.
    func owns(_ owner: String) -> Bool {
        let key = owner.lowercased(), bundle = bundleID.lowercased()
        if key == name.lowercased() || key == bundle { return true }
        guard !bundle.isEmpty else { return false }
        if key.hasPrefix(bundle + ".") || bundle.hasPrefix(key + ".") { return true }
        return bundle.split(separator: ".").dropFirst().contains { $0 == key }
    }
}

public struct OpenFile: Sendable {
    public let path: String
    public let process: String

    public init(path: String, process: String) {
        self.path = path
        self.process = process
    }

    /// Every file and working folder this person's programs have open right now.
    public static func current() -> [OpenFile] {
        let lsof = Process()
        lsof.executableURL = URL(filePath: "/usr/sbin/lsof")
        lsof.arguments = ["-n", "-P", "-w", "-u", String(getuid()), "-F", "cn", "+c", "0"]
        lsof.environment = ["LC_ALL": "en_US.UTF-8"] // otherwise accented names come back escaped
        let output = Pipe()
        lsof.standardOutput = output
        lsof.standardError = FileHandle.nullDevice
        guard (try? lsof.run()) != nil else { return [] }
        let timeout = DispatchWorkItem { lsof.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: timeout)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        lsof.waitUntilExit()
        timeout.cancel()
        return parse(String(decoding: data, as: UTF8.self))
    }

    static func parse(_ text: String) -> [OpenFile] {
        var files: [OpenFile] = []
        var process = ""
        for line in text.split(separator: "\n") {
            if line.first == "c" { process = line.dropFirst().replacingOccurrences(of: "\\x20", with: " ") }
            if line.hasPrefix("n/") { files.append(OpenFile(path: String(line.dropFirst()), process: process)) }
        }
        return files
    }
}

/// What is running and which files are open, for telling what is in use.
public struct Activity: Sendable {
    private let apps: [RunningApp]
    /// Every open path and all of its parent folders, with who is using it.
    private var users: [String: String] = [:]

    public init(apps: [RunningApp] = [], openFiles: [OpenFile] = []) {
        self.apps = apps
        for app in apps { if let path = app.path { mark(path, app.name) } }
        for file in openFiles { mark(file.path, file.process) }
    }

    private mutating func mark(_ path: String, _ user: String) {
        var path = Substring(Self.normal(path))
        while path.count > 1, users[String(path)] == nil {
            users[String(path)] = user
            guard let slash = path.lastIndex(of: "/") else { return }
            path = path[..<slash]
        }
    }

    /// Who is using this file, or anything inside this folder.
    func user(of url: URL, owner: String? = nil) -> String? {
        if let user = users[Self.normal(url.path)] { return user }
        guard let owner else { return nil }
        return apps.first { $0.owns(owner) }?.name
    }

    private static func normal(_ path: String) -> String {
        let path = path.precomposedStringWithCanonicalMapping
        return path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : path
    }
}
