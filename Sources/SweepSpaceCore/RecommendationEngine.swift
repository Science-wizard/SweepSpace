import Foundation

/// Turns a finished scan into a short, ordered list of things worth doing.
public struct RecommendationEngine: Sendable {
    public init() {}

    public func recommendations(for report: ScanReport) -> [Recommendation] {
        var items: [Recommendation] = []
        let now = Date()

        for bucket in report.junkBuckets where bucket.totalBytes >= 50_000_000 {
            items.append(
                Recommendation(
                    id: "junk-\(bucket.category.rawValue)",
                    kind: .junk,
                    title: "Clear \(bucket.category.title)",
                    detail: "\(SizeFormat.count(bucket.itemCount)) files · \(bucket.category.explanation)",
                    bytes: bucket.totalBytes,
                    symbol: bucket.category.symbol,
                    tintHex: bucket.category.tintHex
                )
            )
        }

        if report.duplicateWastedBytes >= 50_000_000 {
            let groups = report.duplicates.count
            let copies = report.duplicates.reduce(0) { $0 + max(0, $1.files.count - 1) }
            items.append(
                Recommendation(
                    id: "duplicates",
                    kind: .duplicates,
                    title: "Remove duplicate copies",
                    detail: "\(SizeFormat.count(groups)) groups · \(SizeFormat.count(copies)) redundant copies of identical files",
                    bytes: report.duplicateWastedBytes,
                    symbol: "doc.on.doc",
                    tintHex: 0x7C8CF8
                )
            )
        }

        let staleBefore = now.addingTimeInterval(-365 * 86_400)
        let staleFiles = report.largeFiles.filter { ($0.modified ?? .distantFuture) < staleBefore }
        let staleBytes = staleFiles.reduce(Int64(0)) { $0 + $1.size }
        if staleBytes >= 500_000_000 {
            items.append(
                Recommendation(
                    id: "stale-files",
                    kind: .staleFiles,
                    title: "Large files you have not opened in a year",
                    detail: "\(SizeFormat.count(staleFiles.count)) files untouched for over 12 months",
                    bytes: staleBytes,
                    symbol: "clock.badge.exclamationmark",
                    tintHex: 0xFFB86B
                )
            )
        }

        if report.snapshot.trashBytes >= 100_000_000 {
            items.append(
                Recommendation(
                    id: "trash",
                    kind: .trash,
                    title: "The Trash still holds files",
                    detail: "Empty it from Finder when you no longer need what is in there.",
                    bytes: report.snapshot.trashBytes,
                    symbol: "trash",
                    tintHex: 0xF87171
                )
            )
        }

        return items.sorted { $0.bytes > $1.bytes }
    }
}
