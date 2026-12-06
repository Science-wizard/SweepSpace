import Foundation

/// Moves files to the Trash, never deletes them outright, and never touches
/// anything the `SafetyGuard` protects.
public struct Cleaner {
    private let fileManager: FileManager
    private let safety: SafetyGuard

    public init(fileManager: FileManager = .default, safety: SafetyGuard = .shared) {
        self.fileManager = fileManager
        self.safety = safety
    }

    public func trash(_ items: [FileItem]) -> CleanupResult {
        var trashed: [URL] = []
        var freed: Int64 = 0
        var failures: [CleanFailure] = []

        for item in items {
            let path = item.url.path

            if let reason = safety.verdict(for: item.url).reason {
                failures.append(CleanFailure(path: path, reason: reason))
                continue
            }

            guard fileManager.fileExists(atPath: path) else {
                failures.append(CleanFailure(path: path, reason: "The file is no longer there."))
                continue
            }

            do {
                try fileManager.trashItem(at: item.url, resultingItemURL: nil)
                trashed.append(item.url)
                freed += item.size
            } catch {
                failures.append(CleanFailure(path: path, reason: error.localizedDescription))
            }
        }

        return CleanupResult(trashedURLs: trashed, freedBytes: freed, failures: failures)
    }
}
