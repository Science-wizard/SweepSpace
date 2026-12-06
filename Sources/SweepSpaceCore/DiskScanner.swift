import CryptoKit
import Foundation

public struct ScanOptions: Sendable {
    /// Folders walked for large files, duplicates and the folder breakdown.
    public var roots: [URL]
    /// Locations outside `roots` that hold junk (system caches, temp folders).
    public var junkRoots: [URL]
    public var minLargeFileSize: Int64
    public var minDuplicateSize: Int64
    public var findDuplicates: Bool
    public var hashBudgetBytes: Int64
    public var maxFiles: Int
    public var includeSystemJunk: Bool

    public init(
        roots: [URL],
        junkRoots: [URL] = [],
        minLargeFileSize: Int64 = 200_000_000,
        minDuplicateSize: Int64 = 1_000_000,
        findDuplicates: Bool = true,
        hashBudgetBytes: Int64 = 6_000_000_000,
        maxFiles: Int = 2_500_000,
        includeSystemJunk: Bool = true
    ) {
        self.roots = roots
        self.junkRoots = junkRoots
        self.minLargeFileSize = minLargeFileSize
        self.minDuplicateSize = minDuplicateSize
        self.findDuplicates = findDuplicates
        self.hashBudgetBytes = hashBudgetBytes
        self.maxFiles = maxFiles
        self.includeSystemJunk = includeSystemJunk
    }

    public static let systemJunkRoots: [URL] = [
        "/Library/Caches",
        "/Library/Logs",
        "/private/tmp",
        "/private/var/tmp",
        "/private/var/log",
    ].map { URL(fileURLWithPath: $0, isDirectory: true) }

    public static func standard(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ScanOptions {
        ScanOptions(roots: [home], junkRoots: systemJunkRoots)
    }
}

public struct DiskScanner {
    private let fileManager: FileManager
    private let catalog: JunkCatalog

    public init(fileManager: FileManager = .default, catalog: JunkCatalog = .shared) {
        self.fileManager = fileManager
        self.catalog = catalog
    }

    public func scan(
        options: ScanOptions,
        progress: @Sendable (ScanProgress) -> Void = { _ in }
    ) -> ScanReport {
        let started = Date()
        var walker = Walker(options: options, catalog: catalog, fileManager: fileManager)

        if options.includeSystemJunk {
            for root in options.junkRoots where !walker.stopped {
                walker.walk(root: root, progress: progress)
            }
        }
        for root in options.roots where !walker.stopped {
            walker.walk(root: root, progress: progress)
        }

        progress(
            ScanProgress(
                phase: .hashing,
                filesScanned: walker.filesScanned,
                bytesScanned: walker.bytesScanned,
                currentPath: "",
                fraction: 0
            )
        )

        var duplicates: [DuplicateGroup] = []
        if options.findDuplicates && !walker.cancelled {
            duplicates = DuplicateFinder(catalog: catalog).groups(
                fromSizeIndex: walker.sizeIndex,
                options: options,
                progress: progress
            )
        }

        progress(
            ScanProgress(
                phase: .finishing,
                filesScanned: walker.filesScanned,
                bytesScanned: walker.bytesScanned,
                fraction: 1
            )
        )

        let report = ScanReport(
            snapshot: DiskUsage.snapshot(home: catalog.home),
            scannedRoots: (options.roots + options.junkRoots).map(\.path),
            filesScanned: walker.filesScanned,
            bytesScanned: walker.bytesScanned,
            largeFiles: Array(walker.largeFiles.sorted { $0.size > $1.size }.prefix(500)),
            junkBuckets: walker.junkBuckets(),
            duplicates: duplicates,
            directories: walker.directoryUsage(),
            duration: Date().timeIntervalSince(started),
            cancelled: walker.cancelled,
            truncated: walker.truncated
        )

        var finished = report
        finished.recommendations = RecommendationEngine().recommendations(for: report)
        return finished
    }
}

// MARK: - Walking

private struct Walker {
    struct Totals {
        var bytes: Int64 = 0
        var count: Int = 0
    }

    struct JunkTotals {
        var bytes: Int64 = 0
        var count: Int = 0
        var items: [FileItem] = []
    }

    private static let keys: [URLResourceKey] = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey,
        .contentModificationDateKey,
    ]
    private static let keySet = Set(keys)
    private static let progressEvery = 1_000

    let options: ScanOptions
    let catalog: JunkCatalog
    let fileManager: FileManager
    let homePath: String

    private(set) var filesScanned = 0
    private(set) var bytesScanned: Int64 = 0
    private(set) var largeFiles: [FileItem] = []
    private(set) var sizeIndex: [Int64: [URL]] = [:]
    private(set) var junk: [JunkCategory: JunkTotals] = [:]
    private(set) var cancelled = false
    private(set) var truncated = false

    private var directoryTotals: [String: Totals] = [:]
    private var lastProgressPath = ""

    var stopped: Bool { cancelled || truncated }

    init(options: ScanOptions, catalog: JunkCatalog, fileManager: FileManager) {
        self.options = options
        self.catalog = catalog
        self.fileManager = fileManager
        self.homePath = fileManager.homeDirectoryForCurrentUser.standardizedFileURL.path
    }

    mutating func walk(root: URL, progress: @Sendable (ScanProgress) -> Void) {
        let rootURL = root.standardizedFileURL
        guard fileManager.fileExists(atPath: rootURL.path) else { return }

        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: Self.keys,
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return }

        while let candidate = enumerator.nextObject() as? URL {
            if Task.isCancelled {
                cancelled = true
                return
            }
            if filesScanned >= options.maxFiles {
                truncated = true
                return
            }
            guard let values = try? candidate.resourceValues(forKeys: Self.keySet),
                  values.isRegularFile == true
            else { continue }

            let size = Int64(
                values.totalFileAllocatedSize
                    ?? values.fileAllocatedSize
                    ?? values.fileSize
                    ?? 0
            )
            record(url: candidate, size: size, modified: values.contentModificationDate)

            if filesScanned % Self.progressEvery == 0 {
                lastProgressPath = displayPath(candidate.path)
                progress(
                    ScanProgress(
                        phase: .reading,
                        filesScanned: filesScanned,
                        bytesScanned: bytesScanned,
                        currentPath: lastProgressPath
                    )
                )
            }
        }

        progress(
            ScanProgress(
                phase: .reading,
                filesScanned: filesScanned,
                bytesScanned: bytesScanned,
                currentPath: displayPath(rootURL.path)
            )
        )
    }

    private mutating func record(url: URL, size: Int64, modified: Date?) {
        filesScanned += 1
        bytesScanned += size

        if let category = catalog.classification(for: url, modified: modified) {
            var totals = junk[category] ?? JunkTotals()
            totals.bytes += size
            totals.count += 1
            if totals.items.count < catalog.maxStoredItemsPerCategory {
                totals.items.append(FileItem(url: url, size: size, modified: modified, category: category))
            }
            junk[category] = totals
            return
        }

        if size >= options.minLargeFileSize {
            largeFiles.append(FileItem(url: url, size: size, modified: modified))
        }
        if options.findDuplicates && size >= options.minDuplicateSize {
            sizeIndex[size, default: []].append(url)
        }

        let bucket = topComponent(in: url.path)
        var totals = directoryTotals[bucket] ?? Totals()
        totals.bytes += size
        totals.count += 1
        directoryTotals[bucket] = totals
    }

    func junkBuckets() -> [JunkBucket] {
        junk.map { category, totals in
            let items = totals.items.sorted { $0.size > $1.size }.prefix(3_000)
            return JunkBucket(
                category: category,
                itemCount: totals.count,
                totalBytes: totals.bytes,
                items: Array(items)
            )
        }
        .sorted { $0.totalBytes > $1.totalBytes }
    }

    func directoryUsage() -> [DirectoryUsage] {
        directoryTotals
            .map { DirectoryUsage(name: $0.key, bytes: $0.value.bytes, fileCount: $0.value.count) }
            .sorted { $0.bytes > $1.bytes }
            .prefix(12)
            .map { $0 }
    }

    private func topComponent(in path: String) -> String {
        let prefix = homePath + "/"
        if path.hasPrefix(prefix) {
            let rest = path.dropFirst(prefix.count)
            return rest.split(separator: "/").first.map(String.init) ?? "~"
        }
        if path.hasPrefix("/") {
            return "/" + (path.split(separator: "/").first.map(String.init) ?? "")
        }
        return "~"
    }

    private func displayPath(_ path: String) -> String {
        let prefix = homePath + "/"
        if path == homePath { return "~" }
        if path.hasPrefix(prefix) { return "~" + path.dropFirst(homePath.count) }
        return path
    }
}
