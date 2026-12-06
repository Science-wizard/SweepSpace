import XCTest
@testable import SweepSpaceCore

final class SizeFormatTests: XCTestCase {
    func testFormatsLikeFinder() {
        XCTAssertEqual(SizeFormat.string(0), "0 KB")
        XCTAssertEqual(SizeFormat.string(12), "12 bytes")
        XCTAssertEqual(SizeFormat.string(4_000), "4.0 KB")
        XCTAssertEqual(SizeFormat.string(812_000_000), "812 MB")
        XCTAssertEqual(SizeFormat.string(1_500_000_000), "1.5 GB")
        XCTAssertEqual(SizeFormat.string(2_000_000_000_000), "2.0 TB")
    }

    func testCountsWithGrouping() {
        XCTAssertEqual(SizeFormat.count(12_345), "12,345")
    }
}

final class SafetyGuardTests: XCTestCase {
    private let guardRail = SafetyGuard()
    private let home = FileManager.default.homeDirectoryForCurrentUser

    func testProtectsSystemRoots() {
        XCTAssertFalse(guardRail.verdict(for: URL(fileURLWithPath: "/System/Library/CoreServices")).isAllowed)
        XCTAssertFalse(guardRail.verdict(for: URL(fileURLWithPath: "/usr/bin/ditto")).isAllowed)
        XCTAssertFalse(guardRail.verdict(for: URL(fileURLWithPath: "/Applications/Safari.app")).isAllowed)
    }

    func testProtectsTheHomeFolderItself() {
        XCTAssertFalse(guardRail.verdict(for: home).isAllowed)
        XCTAssertFalse(guardRail.verdict(for: URL(fileURLWithPath: "/")).isAllowed)
    }

    func testProtectsPersonalFoldersAndAncestors() {
        XCTAssertFalse(guardRail.verdict(for: home.appendingPathComponent("Library/Keychains/login.keychain-db")).isAllowed)
        XCTAssertFalse(guardRail.verdict(for: home.appendingPathComponent("Library")).isAllowed)
        XCTAssertFalse(guardRail.verdict(for: home.appendingPathComponent(".ssh/id_ed25519")).isAllowed)
        XCTAssertFalse(guardRail.verdict(for: home.appendingPathComponent("Pictures/Photos Library.photoslibrary/originals/a.jpeg")).isAllowed)
    }

    func testProtectsApplicationsInsideBundles() {
        let insideApp = home.appendingPathComponent("Applications/Slack.app/Contents/MacOS/Slack")
        XCTAssertFalse(guardRail.verdict(for: insideApp).isAllowed)
    }

    func testAllowsJunkLocations() {
        XCTAssertTrue(guardRail.verdict(for: home.appendingPathComponent("Library/Caches/com.acme.app/cache.db")).isAllowed)
        XCTAssertTrue(guardRail.verdict(for: home.appendingPathComponent("Library/Logs/acme.log")).isAllowed)
        XCTAssertTrue(guardRail.verdict(for: home.appendingPathComponent("Library/Developer/Xcode/DerivedData/A/Build")).isAllowed)
        XCTAssertTrue(guardRail.verdict(for: home.appendingPathComponent("Downloads/Foo.dmg")).isAllowed)
        XCTAssertTrue(guardRail.verdict(for: URL(fileURLWithPath: "/private/tmp/installer.pkg")).isAllowed)
    }
}

final class JunkCatalogTests: XCTestCase {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private lazy var catalog = JunkCatalog(home: home)

    func testClassifiesCaches() {
        let path = home.appendingPathComponent("Library/Caches/com.apple.Safari/WebKit").path
        XCTAssertEqual(catalog.classification(forPath: path, modified: Date()), .applicationCaches)
    }

    func testClassifiesCachesInsideContainers() {
        let path = home.appendingPathComponent("Library/Containers/com.acme.app/Data/Library/Caches/blob").path
        XCTAssertEqual(catalog.classification(forPath: path, modified: Date()), .applicationCaches)
    }

    func testClassifiesLogsAndDeveloperJunk() {
        XCTAssertEqual(
            catalog.classification(forPath: home.appendingPathComponent("Library/Logs/acme.log").path, modified: Date()),
            .logs
        )
        XCTAssertEqual(
            catalog.classification(forPath: home.appendingPathComponent("Library/Developer/Xcode/DerivedData/A/Build/x.o").path, modified: Date()),
            .developerJunk
        )
    }

    func testInstallersOnlyAfterAWeek() {
        let installer = home.appendingPathComponent("Downloads/Big App.dmg").path
        let old = Date().addingTimeInterval(-30 * 86_400)
        XCTAssertEqual(catalog.classification(forPath: installer, modified: old), .installers)
        XCTAssertNil(catalog.classification(forPath: installer, modified: Date()))
        XCTAssertNil(
            catalog.classification(forPath: home.appendingPathComponent("Documents/Big App.dmg").path, modified: old)
        )
    }

    func testLeavesOrdinaryFilesAlone() {
        XCTAssertNil(
            catalog.classification(forPath: home.appendingPathComponent("Documents/notes.md").path, modified: Date())
        )
    }
}

final class DiskScannerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sweepspace-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    private func makeScanner() -> DiskScanner {
        // A catalog rooted at the test folder, so no real junk rule applies.
        DiskScanner(catalog: JunkCatalog(home: root))
    }

    private func options() -> ScanOptions {
        ScanOptions(
            roots: [root],
            junkRoots: [],
            minLargeFileSize: 1_000_000,
            minDuplicateSize: 1_000,
            findDuplicates: true,
            hashBudgetBytes: 1_000_000_000,
            maxFiles: 10_000,
            includeSystemJunk: false
        )
    }

    func testFindsLargeFilesAndDuplicates() throws {
        let big = root.appendingPathComponent("big.bin")
        try TestData.make(3_000_000, seed: 7).write(to: big)
        try TestData.make(3_000_000, seed: 7).write(to: root.appendingPathComponent("big copy.bin"))
        try TestData.make(4_000, seed: 3).write(to: root.appendingPathComponent("small.bin"))
        try Data("hello".utf8).write(to: root.appendingPathComponent("notes.txt"))

        let report = makeScanner().scan(options: options())

        XCTAssertEqual(report.filesScanned, 4)
        XCTAssertEqual(report.largeFiles.count, 2)
        XCTAssertEqual(report.duplicates.count, 1)
        XCTAssertEqual(report.duplicates.first?.files.count, 2)
        XCTAssertEqual(report.duplicateWastedBytes, report.duplicates.first?.sizePerFile ?? 0)
        XCTAssertGreaterThan(report.bytesScanned, 6_000_000)
    }

    func testKeepsDifferentFilesApart() throws {
        try TestData.make(4_000, seed: 1).write(to: root.appendingPathComponent("a.bin"))
        try TestData.make(4_000, seed: 2).write(to: root.appendingPathComponent("b.bin"))

        let report = makeScanner().scan(options: options())
        XCTAssertTrue(report.duplicates.isEmpty)
    }

    func testReportsProgressAndFileBreakdown() throws {
        try TestData.make(2_000_000, seed: 11).write(to: root.appendingPathComponent("movie.mov"))
        let options = ScanOptions(
            roots: [root],
            junkRoots: [],
            minLargeFileSize: 100_000_000,
            minDuplicateSize: 1_000_000,
            findDuplicates: false,
            hashBudgetBytes: 0,
            maxFiles: 10_000,
            includeSystemJunk: false
        )

        let progress = LockedProgress()
        let report = makeScanner().scan(options: options) { update in
            progress.record(update)
        }

        XCTAssertGreaterThan(progress.count, 0)
        XCTAssertEqual(report.filesScanned, 1)
        XCTAssertEqual(report.directories.first?.fileCount, 1)
        XCTAssertGreaterThan(report.directories.first?.bytes ?? 0, 0)
        XCTAssertTrue(report.largeFiles.isEmpty)
    }

    func testSnapshotsTheVolume() {
        let report = makeScanner().scan(options: options())
        XCTAssertGreaterThan(report.snapshot.totalBytes, 0)
        XCTAssertGreaterThanOrEqual(report.snapshot.freeBytes, 0)
        XCTAssertLessThanOrEqual(report.snapshot.usedFraction, 1)
    }
}

final class CleanerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sweepspace-clean-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    func testMovesFilesToTheTrash() throws {
        let file = root.appendingPathComponent("trash-me.txt")
        try Data("bye".utf8).write(to: file)

        let result = Cleaner().trash([FileItem(url: file, size: 3, modified: Date(), category: .temporaryFiles)])

        XCTAssertEqual(result.trashedCount, 1)
        XCTAssertEqual(result.freedBytes, 3)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testRefusesProtectedPaths() {
        let protected = FileItem(
            url: URL(fileURLWithPath: "/System/Library/CoreServices/SystemVersion.plist"),
            size: 100,
            modified: nil
        )
        let result = Cleaner().trash([protected])

        XCTAssertEqual(result.trashedCount, 0)
        XCTAssertEqual(result.failures.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: protected.url.path))
    }

    func testReportsMissingFiles() {
        let missing = FileItem(url: root.appendingPathComponent("never-was.txt"), size: 1, modified: nil)
        let result = Cleaner().trash([missing])

        XCTAssertEqual(result.trashedCount, 0)
        XCTAssertEqual(result.failures.first?.reason, "The file is no longer there.")
    }
}

final class RecommendationEngineTests: XCTestCase {
    func testRecommendsBigJunkAndDuplicates() {
        let snapshot = StorageSnapshot(totalBytes: 500_000_000_000, freeBytes: 100_000_000_000, trashBytes: 0)
        let bucket = JunkBucket(
            category: .applicationCaches,
            itemCount: 120,
            totalBytes: 900_000_000,
            items: []
        )
        let duplicates = [
            DuplicateGroup(
                hash: "abc",
                files: [
                    FileItem(url: URL(fileURLWithPath: "/tmp/a"), size: 400_000_000, modified: Date()),
                    FileItem(url: URL(fileURLWithPath: "/tmp/b"), size: 400_000_000, modified: Date()),
                ]
            )
        ]
        let report = ScanReport(
            snapshot: snapshot,
            junkBuckets: [bucket],
            duplicates: duplicates
        )

        let recommendations = RecommendationEngine().recommendations(for: report)

        XCTAssertEqual(recommendations.map(\.kind), [.junk, .duplicates])
        XCTAssertEqual(recommendations.first?.bytes, 900_000_000)
        XCTAssertEqual(report.recoverableBytes, 1_300_000_000)
    }

    func testIgnoresSmallAmounts() {
        let snapshot = StorageSnapshot(totalBytes: 500_000_000_000, freeBytes: 100_000_000_000, trashBytes: 0)
        let bucket = JunkBucket(category: .logs, itemCount: 2, totalBytes: 1_000, items: [])
        let report = ScanReport(snapshot: snapshot, junkBuckets: [bucket])

        XCTAssertTrue(RecommendationEngine().recommendations(for: report).isEmpty)
    }
}

final class CommandLineInterfaceTests: XCTestCase {
    func testIgnoresAppLaunches() {
        XCTAssertNil(CommandLineInterface.command(from: ["/Applications/SweepSpace.app/Contents/MacOS/SweepSpace"]))
        XCTAssertNil(CommandLineInterface.command(from: ["SweepSpace", "-psn_0_12345"]))
    }

    func testParsesScanArguments() {
        let command = CommandLineInterface.command(from: ["SweepSpace", "--scan", "/tmp", "--json", "--no-duplicates"])
        XCTAssertEqual(command?.root.path, "/tmp")
        XCTAssertEqual(command?.json, true)
        XCTAssertEqual(command?.findDuplicates, false)
    }

    func testSummaryMentionsWhatItFound() {
        let snapshot = StorageSnapshot(totalBytes: 500_000_000_000, freeBytes: 100_000_000_000, trashBytes: 0)
        let report = ScanReport(
            snapshot: snapshot,
            filesScanned: 10,
            bytesScanned: 1_200_000_000,
            junkBuckets: [JunkBucket(category: .applicationCaches, itemCount: 3, totalBytes: 500_000_000, items: [])]
        )
        let text = CommandLineInterface.summary(for: report, elapsed: 1.5)

        XCTAssertTrue(text.contains("Application Caches"))
        XCTAssertTrue(text.contains("Recoverable"))
    }
}

/// Collects progress callbacks, which arrive from the scanning task.
private final class LockedProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var updates: [ScanProgress] = []

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return updates.count
    }

    func record(_ update: ScanProgress) {
        lock.lock()
        updates.append(update)
        lock.unlock()
    }
}


/// Random-looking, but reproducible, file contents: two calls with the same seed
/// produce identical bytes, which is what duplicate detection needs.
enum TestData {
    static func make(_ count: Int, seed: UInt64) -> Data {
        var state = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var block = Data(count: 4_096)
        block.withUnsafeMutableBytes { raw in
            for index in raw.indices {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                raw[index] = UInt8(truncatingIfNeeded: state >> 33)
            }
        }
        var data = Data(capacity: count)
        while data.count < count {
            data.append(block)
        }
        return data.prefix(count)
    }
}
