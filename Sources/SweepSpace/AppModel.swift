import AppKit
import Foundation
import SweepSpaceCore

@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case scanning
        case ready
        case cleaning
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var report: ScanReport?
    @Published private(set) var progress: ScanProgress?
    @Published private(set) var lastCleanup: CleanupResult?
    @Published var errorMessage: String?

    @Published var selectedJunkCategories: Set<JunkCategory> = []
    @Published var selectedItemPaths: Set<String> = []

    // Scan settings, applied on the next scan.
    @Published var minLargeFileSizeMB: Int = 200
    @Published var findDuplicates: Bool = true
    @Published var includeSystemJunk: Bool = true

    private var scanTask: Task<Void, Never>?
    private var cleaningTask: Task<Void, Never>?
    private var lastProgressUpdate: Date?

    var isBusy: Bool { phase == .scanning || phase == .cleaning }

    var selectedJunkBytes: Int64 {
        junkBuckets(selected: true).reduce(0) { $0 + $1.totalBytes }
    }

    var selectedJunkItemCount: Int {
        junkBuckets(selected: true).reduce(0) { $0 + $1.itemCount }
    }

    var selectedJunkItems: [FileItem] {
        junkBuckets(selected: true).flatMap(\.items)
    }

    private func junkBuckets(selected: Bool) -> [JunkBucket] {
        (report?.junkBuckets ?? []).filter { selectedJunkCategories.contains($0.category) }
    }

    // MARK: - Scanning

    func startScan() {
        guard !isBusy else { return }

        errorMessage = nil
        lastCleanup = nil
        report = report // keep the last report visible while re-scanning
        selectedItemPaths = []
        selectedJunkCategories = []
        progress = ScanProgress(phase: .reading, filesScanned: 0, bytesScanned: 0)
        phase = .scanning
        lastProgressUpdate = Date()

        var options = ScanOptions.standard()
        options.minLargeFileSize = Int64(max(minLargeFileSizeMB, 1)) * 1_000_000
        options.findDuplicates = findDuplicates
        options.includeSystemJunk = includeSystemJunk

        scanTask = Task { [weak self] in
            let report = await ScannerBridge.scan(options: options) { update in
                Task { @MainActor [weak self] in self?.receive(update) }
            }
            guard !Task.isCancelled else { return }
            self?.finish(report)
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        progress = nil
        phase = report == nil ? .idle : .ready
    }

    private func receive(_ update: ScanProgress) {
        guard phase == .scanning else { return }
        if update.phase == .reading, let last = lastProgressUpdate, Date().timeIntervalSince(last) < 0.12 {
            return
        }
        lastProgressUpdate = Date()
        progress = update
    }

    private func finish(_ report: ScanReport) {
        self.report = report
        progress = nil
        scanTask = nil
        phase = .ready

        guard !report.cancelled else { return }
        selectedJunkCategories = Set(report.junkBuckets.filter { $0.totalBytes >= 5_000_000 }.map(\.category))
        if report.filesScanned == 0, !FileManager.default.isReadableFile(atPath: FileManager.default.homeDirectoryForCurrentUser.path) {
            errorMessage = "SweepSpace could not read your home folder. Grant it access in System Settings › Privacy & Security › Files and Folders."
        }
    }

    // MARK: - Cleaning

    func toggle(_ category: JunkCategory) {
        if selectedJunkCategories.contains(category) {
            selectedJunkCategories.remove(category)
        } else {
            selectedJunkCategories.insert(category)
        }
    }

    func cleanSelectedJunk() {
        trash(selectedJunkItems)
    }

    func trash(_ items: [FileItem]) {
        guard !items.isEmpty, !isBusy else { return }

        phase = .cleaning
        cleaningTask = Task { [weak self] in
            let result = await CleanerBridge.trash(items)
            self?.apply(result)
        }
    }

    private func apply(_ result: CleanupResult) {
        cleaningTask = nil
        lastCleanup = result
        phase = report == nil ? .idle : .ready
        selectedItemPaths = []

        guard let report, !result.removedPaths.isEmpty else { return }
        let updated = ReportUpdater.removing(result.removedPaths, freed: result.freedBytes, from: report)
        self.report = updated
        selectedJunkCategories = selectedJunkCategories.filter { category in
            updated.junkBuckets.contains { $0.category == category }
        }
    }

    func dismissCleanupSummary() {
        lastCleanup = nil
    }

    // MARK: - Finder

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openTrash() {
        let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        NSWorkspace.shared.open(trash)
    }
}

// MARK: - Bridges

/// Runs the scanner away from the main actor, so the window keeps drawing.
private enum ScannerBridge {
    static func scan(
        options: ScanOptions,
        progress: @escaping @Sendable (ScanProgress) -> Void
    ) async -> ScanReport {
        await Task.detached(priority: .userInitiated) {
            DiskScanner().scan(options: options, progress: progress)
        }.value
    }
}

private enum CleanerBridge {
    static func trash(_ items: [FileItem]) async -> CleanupResult {
        await Task.detached(priority: .userInitiated) {
            Cleaner().trash(items)
        }.value
    }
}

// MARK: - Reports after a clean

enum ReportUpdater {
    static func removing(_ paths: Set<String>, freed: Int64, from report: ScanReport) -> ScanReport {
        var updated = report

        updated.largeFiles = report.largeFiles.filter { !paths.contains($0.url.path) }

        updated.duplicates = report.duplicates.compactMap { group in
            let kept = group.files.filter { !paths.contains($0.url.path) }
            guard kept.count > 1 else { return nil }
            return DuplicateGroup(hash: group.hash, files: kept)
        }

        updated.junkBuckets = report.junkBuckets.compactMap { bucket in
            let removed = bucket.items.filter { paths.contains($0.url.path) }
            guard !removed.isEmpty else { return bucket }
            let kept = bucket.items.filter { !paths.contains($0.url.path) }
            let bytes = removed.reduce(Int64(0)) { $0 + $1.size }
            let remainingCount = max(0, bucket.itemCount - removed.count)
            guard remainingCount > 0 else { return nil }
            return JunkBucket(
                category: bucket.category,
                itemCount: remainingCount,
                totalBytes: max(0, bucket.totalBytes - bytes),
                items: kept
            )
        }

        updated.snapshot.trashBytes = report.snapshot.trashBytes + freed
        updated.recommendations = RecommendationEngine().recommendations(for: updated)
        return updated
    }
}
