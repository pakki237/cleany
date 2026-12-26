import AppKit
import CleanyCore
import SwiftUI

/// Black in dark mode, white in light mode. Colour is kept for the storage categories.
enum Theme {
    static let canvas = dynamic(light: 0xFFFFFF, dark: 0x000000)
    static let card = dynamic(light: 0xF5F5F7, dark: 0x1C1C1E)
    static let free = dynamic(light: 0xE5E5EA, dark: 0x2C2C2E)
    static let ink = dynamic(light: 0x000000, dark: 0xFFFFFF)
    static let inkReversed = dynamic(light: 0xFFFFFF, dark: 0x000000)

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                           blue: Double(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

extension StorageKind {
    var title: String {
        switch self {
        case .applications: "Applications"
        case .documents: "Documents"
        case .downloads: "Downloads"
        case .photos: "Photos"
        case .movies: "Movies"
        case .music: "Music"
        case .junk: "Caches & Junk"
        case .developer: "Developer"
        case .musicCreation: "Music Creation"
        case .mail: "Mail"
        case .iCloud: "iCloud Drive"
        case .shared: "Other Users & Shared"
        case .trash: "Trash"
        case .systemData: "System Data"
        case .macOS: "macOS"
        }
    }

    var symbol: String {
        switch self {
        case .applications: "square.grid.2x2.fill"
        case .documents: "doc.fill"
        case .downloads: "arrow.down.circle.fill"
        case .photos: "photo.fill"
        case .movies: "film.fill"
        case .music: "music.note"
        case .junk: "sparkles"
        case .developer: "hammer.fill"
        case .musicCreation: "guitars.fill"
        case .mail: "envelope.fill"
        case .iCloud: "icloud.fill"
        case .shared: "person.2.fill"
        case .trash: "trash.fill"
        case .systemData: "gearshape.fill"
        case .macOS: "laptopcomputer"
        }
    }

    var color: Color {
        switch self {
        case .applications: .red
        case .documents: .orange
        case .downloads: .blue
        case .photos: .yellow
        case .movies: .purple
        case .music: .pink
        case .junk: .cyan
        case .developer: .indigo
        case .musicCreation: .green
        case .mail: .teal
        case .iCloud: .mint
        case .shared: Color(nsColor: .systemBrown).opacity(0.7)
        case .trash: .brown
        case .systemData: Color(nsColor: .systemGray)
        case .macOS: Color(nsColor: .systemGray).opacity(0.55)
        }
    }

    var explanation: String {
        switch self {
        case .applications: "Apps installed on this Mac. Apps that are open can't be removed."
        case .documents: "Your Documents, Desktop and other folders in your home."
        case .downloads: "Files you've downloaded. Often a good place to find things you no longer need."
        case .photos: "Everything in your Pictures folder. Manage your Photos library in the Photos app."
        case .movies: "Everything in your Movies folder."
        case .music: "Everything in your Music folder."
        case .junk: "Temporary files that apps and tools can make again."
        case .developer: "Xcode and coding tools. Remove tools with the app that installed them."
        case .musicCreation: "Sounds and plug-ins for music apps. Remove extra sounds inside GarageBand or Logic."
        case .mail: "Your messages and attachments. Manage these in Mail."
        case .iCloud: "Files kept in iCloud Drive. Manage these in Finder."
        case .shared: "Files that belong to other people or are shared by everyone on this Mac."
        case .trash: "Files waiting to be deleted. Empty the Trash in Finder to free this space."
        case .systemData: "What macOS and your apps store for themselves. Cleany only removes the parts that can be made again."
        case .macOS: "The operating system itself. It can't be removed."
        }
    }
}

extension JunkGroup {
    var title: String {
        switch self {
        case .appCaches: "App caches"
        case .graphics: "Graphics caches"
        case .webCaches: "Caches inside apps"
        case .developer: "Developer files"
        case .logs: "Logs"
        }
    }

    var explanation: String {
        switch self {
        case .appCaches: "Kept so apps open faster. Apps rebuild them."
        case .graphics: "Graphics that games and apps prepared earlier. The first launch afterwards may be slower."
        case .webCaches: "Page data and downloaded updates. Your chats, logins and saved games stay."
        case .developer: "Downloads and build files from coding tools. They can be made again."
        case .logs: "Old activity and crash records. Only useful when troubleshooting."
        }
    }
}

extension Int64 {
    var asSize: String { formatted(.byteCount(style: .file, spellsOutZero: false)) }
}

extension Int {
    var asItems: String { self == 1 ? "1 item" : "\(self) items" }
}

extension CleanResult {
    var headline: String {
        if count == 0 { return "Nothing was removed" }
        return mode == .trash ? "\(bytes.asSize) moved to the Trash" : "\(bytes.asSize) deleted"
    }

    var detail: String? {
        var lines: [String] = []
        if count > 0, mode == .trash { lines.append("Empty the Trash to get the space back.") }
        if !failures.isEmpty {
            let names = failures.prefix(3).map { "\($0.name) (\($0.reason))" }.joined(separator: ", ")
            let more = failures.count > 3 ? " and \(failures.count - 3) more" : ""
            lines.append("Left alone: \(names)\(more).")
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }
}
