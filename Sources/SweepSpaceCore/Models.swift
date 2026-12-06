import Foundation

// MARK: - Junk categories

public enum JunkCategory: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case applicationCaches
    case temporaryFiles
    case logs
    case installers
    case developerJunk
    case appSupport

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .applicationCaches: return "Application Caches"
        case .temporaryFiles: return "Temporary Files"
        case .logs: return "Logs & Crash Reports"
        case .installers: return "Leftover Installers"
        case .developerJunk: return "Developer Junk"
        case .appSupport: return "App Support Leftovers"
        }
    }

    public var symbol: String {
        switch self {
        case .applicationCaches: return "shippingbox"
        case .temporaryFiles: return "clock.arrow.circlepath"
        case .logs: return "doc.text.magnifyingglass"
        case .installers: return "opticaldisc"
        case .developerJunk: return "hammer"
        case .appSupport: return "folder.badge.questionmark"
        }
    }

    public var tintHex: UInt32 {
        switch self {
        case .applicationCaches: return 0x7C8CF8
        case .temporaryFiles: return 0x4FD1C5
        case .logs: return 0xFFB86B
        case .installers: return 0xE879F9
        case .developerJunk: return 0x60A5FA
        case .appSupport: return 0xA3E635
        }
    }

    /// Why SweepSpace considers these files removable.
    public var explanation: String {
        switch self {
        case .applicationCaches:
            return "Apps rebuild caches on demand. Removing them costs a little speed on the next launch, never your data."
        case .temporaryFiles:
            return "Scratch files left behind by apps and installers. Safe to remove once they are a day old."
        case .logs:
            return "Diagnostic and crash logs, useful while troubleshooting but usually not afterwards."
        case .installers:
            return "Disk images and packages you already installed. Downloads older than a week only."
        case .developerJunk:
            return "Build products, simulator caches and package-manager caches. Tools regenerate them on the next build."
        case .appSupport:
            return "Saved window state for apps you have not opened in a month, rebuilt when needed."
        }
    }
}

// MARK: - Files

public struct FileItem: Codable, Identifiable, Hashable, Sendable {
    public var url: URL
    public var size: Int64
    public var modified: Date?
    public var category: JunkCategory?

    public init(url: URL, size: Int64, modified: Date? = nil, category: JunkCategory? = nil) {
        self.url = url
        self.size = size
        self.modified = modified
        self.category = category
    }

    public var id: String { url.path }
    public var name: String { url.lastPathComponent }
    public var formattedSize: String { SizeFormat.string(size) }

    public var folder: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let parent = url.deletingLastPathComponent().standardizedFileURL.path
        if parent.hasPrefix(home) {
            return "~" + parent.dropFirst(home.count)
        }
        return parent
    }
}

// MARK: - Storage

public struct StorageSnapshot: Codable, Hashable, Sendable {
    public var totalBytes: Int64
    public var freeBytes: Int64
    public var trashBytes: Int64
    public var computedAt: Date

    public init(totalBytes: Int64, freeBytes: Int64, trashBytes: Int64, computedAt: Date = Date()) {
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.trashBytes = trashBytes
        self.computedAt = computedAt
    }

    public var usedBytes: Int64 { max(0, totalBytes - freeBytes) }
    public var usedFraction: Double { totalBytes > 0 ? min(1, Double(usedBytes) / Double(totalBytes)) : 0 }
}

// MARK: - Breakdowns

public struct DirectoryUsage: Codable, Identifiable, Hashable, Sendable {
    public var name: String
    public var bytes: Int64
    public var fileCount: Int

    public init(name: String, bytes: Int64, fileCount: Int) {
        self.name = name
        self.bytes = bytes
        self.fileCount = fileCount
    }

    public var id: String { name }
}

public struct JunkBucket: Codable, Identifiable, Hashable, Sendable {
    public var category: JunkCategory
    public var itemCount: Int
    public var totalBytes: Int64
    public var items: [FileItem]

    public init(category: JunkCategory, itemCount: Int, totalBytes: Int64, items: [FileItem]) {
        self.category = category
        self.itemCount = itemCount
        self.totalBytes = totalBytes
        self.items = items
    }

    public var id: String { category.rawValue }
}

public struct DuplicateGroup: Codable, Identifiable, Hashable, Sendable {
    public var hash: String
    public var files: [FileItem]

    public init(hash: String, files: [FileItem]) {
        self.hash = hash
        self.files = files
    }

    public var id: String { hash }
    public var sizePerFile: Int64 { files.first?.size ?? 0 }
    public var wastedBytes: Int64 { Int64(max(0, files.count - 1)) * sizePerFile }
    public var shortHash: String { String(hash.prefix(12)) }

    /// The copy SweepSpace suggests keeping: the most recently modified file.
    public var suggestedKeeper: FileItem? {
        files.max { lhs, rhs in
            (lhs.modified ?? .distantPast) < (rhs.modified ?? .distantPast)
        }
    }
}

public struct Recommendation: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case junk
        case duplicates
        case staleFiles
        case trash
    }

    public var id: String
    public var kind: Kind
    public var title: String
    public var detail: String
    public var bytes: Int64
    public var symbol: String
    public var tintHex: UInt32

    public init(id: String, kind: Kind, title: String, detail: String, bytes: Int64, symbol: String, tintHex: UInt32) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.bytes = bytes
        self.symbol = symbol
        self.tintHex = tintHex
    }
}

// MARK: - Progress

public struct ScanProgress: Sendable, Equatable {
    public enum Phase: String, Sendable {
        case reading
        case hashing
        case finishing
    }

    public var phase: Phase
    public var filesScanned: Int
    public var bytesScanned: Int64
    public var currentPath: String
    public var fraction: Double?

    public init(phase: Phase, filesScanned: Int, bytesScanned: Int64, currentPath: String = "", fraction: Double? = nil) {
        self.phase = phase
        self.filesScanned = filesScanned
        self.bytesScanned = bytesScanned
        self.currentPath = currentPath
        self.fraction = fraction
    }

    public var phaseTitle: String {
        switch phase {
        case .reading: return "Reading your disk"
        case .hashing: return "Comparing duplicate contents"
        case .finishing: return "Preparing recommendations"
        }
    }
}

// MARK: - Report

public struct ScanReport: Codable, Sendable {
    public var snapshot: StorageSnapshot
    public var scannedRoots: [String]
    public var filesScanned: Int
    public var bytesScanned: Int64
    public var largeFiles: [FileItem]
    public var junkBuckets: [JunkBucket]
    public var duplicates: [DuplicateGroup]
    public var directories: [DirectoryUsage]
    public var recommendations: [Recommendation]
    public var duration: Double
    public var cancelled: Bool
    public var truncated: Bool
    public var generatedAt: Date

    public init(
        snapshot: StorageSnapshot,
        scannedRoots: [String] = [],
        filesScanned: Int = 0,
        bytesScanned: Int64 = 0,
        largeFiles: [FileItem] = [],
        junkBuckets: [JunkBucket] = [],
        duplicates: [DuplicateGroup] = [],
        directories: [DirectoryUsage] = [],
        recommendations: [Recommendation] = [],
        duration: Double = 0,
        cancelled: Bool = false,
        truncated: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.snapshot = snapshot
        self.scannedRoots = scannedRoots
        self.filesScanned = filesScanned
        self.bytesScanned = bytesScanned
        self.largeFiles = largeFiles
        self.junkBuckets = junkBuckets
        self.duplicates = duplicates
        self.directories = directories
        self.recommendations = recommendations
        self.duration = duration
        self.cancelled = cancelled
        self.truncated = truncated
        self.generatedAt = generatedAt
    }

    public var junkBytes: Int64 { junkBuckets.reduce(0) { $0 + $1.totalBytes } }
    public var junkItemCount: Int { junkBuckets.reduce(0) { $0 + $1.itemCount } }
    public var duplicateWastedBytes: Int64 { duplicates.reduce(0) { $0 + $1.wastedBytes } }
    public var recoverableBytes: Int64 { junkBytes + duplicateWastedBytes }
    public var largeFileBytes: Int64 { largeFiles.reduce(0) { $0 + $1.size } }
}

// MARK: - Cleanup

public struct CleanFailure: Codable, Identifiable, Hashable, Sendable {
    public var path: String
    public var reason: String

    public init(path: String, reason: String) {
        self.path = path
        self.reason = reason
    }

    public var id: String { path }
}

public struct CleanupResult: Codable, Sendable {
    public var trashedURLs: [URL]
    public var freedBytes: Int64
    public var failures: [CleanFailure]
    public var finishedAt: Date

    public init(trashedURLs: [URL] = [], freedBytes: Int64 = 0, failures: [CleanFailure] = [], finishedAt: Date = Date()) {
        self.trashedURLs = trashedURLs
        self.freedBytes = freedBytes
        self.failures = failures
        self.finishedAt = finishedAt
    }

    public var trashedCount: Int { trashedURLs.count }
    public var removedPaths: Set<String> { Set(trashedURLs.map(\.path)) }
    public var summary: String {
        guard trashedCount > 0 else {
            return failures.isEmpty ? "Nothing needed cleaning." : "\(failures.count) items could not be moved."
        }
        let base = "Moved \(SizeFormat.count(trashedCount)) items to the Trash, freeing \(SizeFormat.string(freedBytes))"
        return failures.isEmpty ? base : base + " · \(failures.count) skipped"
    }
}
