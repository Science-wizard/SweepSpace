import Foundation

public enum DiskUsage {
    /// The volume behind the home folder, plus the size of the Trash.
    public static func snapshot(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> StorageSnapshot {
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        let values = try? home.resourceValues(forKeys: keys)
        let total = Int64(values?.volumeTotalCapacity ?? 0)
        let important = values?.volumeAvailableCapacityForImportantUsage ?? 0
        let plain = Int64(values?.volumeAvailableCapacity ?? 0)
        let free = important > 0 ? Int64(important) : plain
        return StorageSnapshot(totalBytes: total, freeBytes: free, trashBytes: trashSize(home: home))
    }

    public static func trashSize(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Int64 {
        directorySize(at: home.appendingPathComponent(".Trash", isDirectory: true))
    }

    public static func directorySize(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: Int64 = 0
        while let fileURL = enumerator.nextObject() as? URL {
            guard let values = try? fileURL.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }
}
