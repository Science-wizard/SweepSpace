import Foundation

/// The headless half of SweepSpace: `SweepSpace --scan ~/Projects` prints what
/// the app would show, so scans can be checked and scripted from a terminal.
public enum CommandLineInterface {
    public struct Command: Sendable {
        public var root: URL
        public var json: Bool
        public var minLargeFileSize: Int64
        public var findDuplicates: Bool
        public var includeSystemJunk: Bool
    }

    public static let usage = """
    SweepSpace — macOS storage analysis

    Usage:
      SweepSpace                     Open the app
      SweepSpace --scan [path]        Scan a folder in the terminal (default: home)
        --json                        Print the full report as JSON
        --min-large <MB>              Smallest "large file" to report (default 200)
        --no-duplicates               Skip duplicate detection
        --no-system-junk              Skip system caches and temp folders
        --help                        Show this text
    """

    public static func wantsHelp(_ arguments: [String]) -> Bool {
        arguments.dropFirst().contains { $0 == "--help" || $0 == "-h" }
    }

    /// Returns a command only when SweepSpace was started headless.
    public static func command(from arguments: [String]) -> Command? {
        let args = Array(arguments.dropFirst())
        guard args.contains("--scan") || args.contains("--json") else { return nil }

        var root = FileManager.default.homeDirectoryForCurrentUser
        if let index = args.firstIndex(of: "--scan"), index + 1 < args.count, !args[index + 1].hasPrefix("-") {
            root = URL(fileURLWithPath: (args[index + 1] as NSString).expandingTildeInPath, isDirectory: true)
        }

        var minLarge: Int64 = 200_000_000
        if let index = args.firstIndex(of: "--min-large"), index + 1 < args.count, let megabytes = Int64(args[index + 1]) {
            minLarge = megabytes * 1_000_000
        }

        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        return Command(
            root: root.standardizedFileURL,
            json: args.contains("--json"),
            minLargeFileSize: minLarge,
            findDuplicates: !args.contains("--no-duplicates"),
            includeSystemJunk: !args.contains("--no-system-junk") && root.path == home
        )
    }

    public static func run(_ command: Command) -> Int32 {
        var options = ScanOptions.standard()
        options.roots = [command.root]
        options.junkRoots = ScanOptions.systemJunkRoots
        options.minLargeFileSize = command.minLargeFileSize
        options.findDuplicates = command.findDuplicates
        options.includeSystemJunk = command.includeSystemJunk

        let started = Date()
        let report = DiskScanner().scan(options: options)
        let elapsed = Date().timeIntervalSince(started)

        if command.json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            guard let data = try? encoder.encode(report), let text = String(data: data, encoding: .utf8) else {
                FileHandle.standardError.write(Data("Could not encode the report.\n".utf8))
                return 1
            }
            print(text)
            return 0
        }

        print(summary(for: report, elapsed: elapsed))
        return 0
    }

    // MARK: - Text

    public static func summary(for report: ScanReport, elapsed: Double) -> String {
        var lines: [String] = []

        let snapshot = report.snapshot
        lines.append("SweepSpace — storage analysis")
        lines.append(
            "Volume: \(SizeFormat.string(snapshot.totalBytes)) total"
                + " · \(SizeFormat.string(snapshot.usedBytes)) used"
                + " · \(SizeFormat.string(snapshot.freeBytes)) free"
                + " · Trash \(SizeFormat.string(snapshot.trashBytes))"
        )
        lines.append(
            "Scanned: \(SizeFormat.count(report.filesScanned)) files"
                + " · \(SizeFormat.string(report.bytesScanned)) walked"
                + String(format: " · in %.2fs", elapsed)
        )
        if report.cancelled { lines.append("Scan cancelled — showing what was read so far.") }
        if report.truncated { lines.append("Scan stopped at the file limit — results are partial.") }

        lines.append("")
        if report.junkBuckets.isEmpty {
            lines.append("Junk: nothing found")
        } else {
            lines.append("Junk: \(SizeFormat.string(report.junkBytes)) in \(SizeFormat.count(report.junkItemCount)) files")
            for bucket in report.junkBuckets {
                let title = bucket.category.title.padding(toLength: 24, withPad: " ", startingAt: 0)
                lines.append(
                    "  " + title + SizeFormat.string(bucket.totalBytes).leftPadded(to: 10)
                        + "   \(SizeFormat.count(bucket.itemCount)) files"
                )
            }
        }

        lines.append("")
        if report.largeFiles.isEmpty {
            lines.append("Large files: none found")
        } else {
            lines.append("Large files: \(SizeFormat.count(report.largeFiles.count)) · \(SizeFormat.string(report.largeFileBytes))")
            for item in report.largeFiles.prefix(10) {
                lines.append("  " + item.formattedSize.leftPadded(to: 10) + "  " + item.url.path)
            }
            if report.largeFiles.count > 10 {
                lines.append("  … and \(report.largeFiles.count - 10) more")
            }
        }

        lines.append("")
        if report.duplicates.isEmpty {
            lines.append("Duplicates: none found")
        } else {
            lines.append(
                "Duplicates: \(report.duplicates.count) groups"
                    + " · \(SizeFormat.string(report.duplicateWastedBytes)) recoverable"
            )
            for group in report.duplicates.prefix(10) {
                lines.append(
                    "  " + group.shortHash + "  " + SizeFormat.string(group.sizePerFile).leftPadded(to: 10)
                        + "  ×\(group.files.count)  " + (group.files.first?.url.path ?? "")
                )
            }
        }

        if !report.recommendations.isEmpty {
            lines.append("")
            lines.append("Recommendations")
            for recommendation in report.recommendations.prefix(6) {
                lines.append("  • " + recommendation.title + " — " + SizeFormat.string(recommendation.bytes))
                lines.append("      " + recommendation.detail)
            }
        }

        lines.append("")
        lines.append("Recoverable: \(SizeFormat.string(report.recoverableBytes))")
        return lines.joined(separator: "\n")
    }
}

private extension String {
    func leftPadded(to width: Int) -> String {
        count >= width ? self : String(repeating: " ", count: width - count) + self
    }
}
