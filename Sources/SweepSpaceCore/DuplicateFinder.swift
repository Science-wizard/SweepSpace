import CryptoKit
import Foundation

/// Finds files with identical contents: group by size, prune with a hash of the
/// first few kilobytes, then confirm with a full SHA-256 of the whole file.
public struct DuplicateFinder: Sendable {
    private static let headBytes = 8_192
    private static let chunkBytes = 1_048_576

    private let catalog: JunkCatalog

    public init(catalog: JunkCatalog = .shared) {
        self.catalog = catalog
    }

    public func groups(
        fromSizeIndex sizeIndex: [Int64: [URL]],
        options: ScanOptions,
        progress: @Sendable (ScanProgress) -> Void = { _ in }
    ) -> [DuplicateGroup] {
        let candidates = sizeIndex
            .filter { $0.value.count > 1 }
            .sorted { $0.key > $1.key }

        let totalBytes = candidates.reduce(Int64(0)) { $0 + $1.key * Int64($1.value.count) }
        var hashedBytes: Int64 = 0
        var budget = options.hashBudgetBytes
        var results: [DuplicateGroup] = []

        for candidate in candidates {
            if Task.isCancelled { break }
            if budget <= 0 { break }

            let size = candidate.key
            let urls = candidate.value

            var byHead: [String: [URL]] = [:]
            for url in urls {
                if let digest = try? headDigest(of: url) {
                    byHead[digest, default: []].append(url)
                }
            }

            for sameHead in byHead.values where sameHead.count > 1 {
                var byContent: [String: [URL]] = [:]
                for url in sameHead {
                    if Task.isCancelled { break }
                    guard let digest = try? digest(of: url) else { continue }
                    byContent[digest, default: []].append(url)
                    hashedBytes += size
                    budget -= size
                }

                for identical in byContent where identical.value.count > 1 {
                    let files = identical.value
                        .map { FileItem(url: $0, size: size, modified: modificationDate(of: $0)) }
                        .sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
                    results.append(DuplicateGroup(hash: identical.key, files: files))
                }
            }

            let fraction = totalBytes > 0 ? min(1, Double(hashedBytes) / Double(totalBytes)) : nil
            progress(
                ScanProgress(
                    phase: .hashing,
                    filesScanned: urls.count,
                    bytesScanned: hashedBytes,
                    currentPath: SizeFormat.string(size) + " candidate",
                    fraction: fraction
                )
            )
        }

        return results
            .filter { $0.files.count > 1 }
            .sorted { $0.wastedBytes > $1.wastedBytes }
    }

    // MARK: - Hashing

    private func headDigest(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: Self.headBytes) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func digest(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: Self.chunkBytes), !chunk.isEmpty {
            hasher.update(data: chunk)
            if Task.isCancelled { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }
}
