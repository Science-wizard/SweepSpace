import Foundation

/// One location on disk that SweepSpace knows how to classify.
public struct JunkRule: Sendable, Hashable {
    public var prefix: String
    public var category: JunkCategory
    /// Requires this exact folder name somewhere below `prefix`
    /// (catches `~/Library/Containers/<app>/Data/Library/Caches`).
    public var component: String?
    public var minAgeDays: Int?
    public var extensions: Set<String>

    public init(
        prefix: String,
        category: JunkCategory,
        component: String? = nil,
        minAgeDays: Int? = nil,
        extensions: Set<String> = []
    ) {
        self.prefix = prefix
        self.category = category
        self.component = component
        self.minAgeDays = minAgeDays
        self.extensions = extensions
    }

    public func match(path: String, modified: Date?, now: Date = Date()) -> JunkCategory? {
        guard path == prefix || path.hasPrefix(prefix + "/") else { return nil }

        if !extensions.isEmpty {
            let ext = (path as NSString).pathExtension.lowercased()
            guard extensions.contains(ext) else { return nil }
        }

        if let component {
            let relative = path == prefix ? "" : String(path.dropFirst(prefix.count + 1))
            let parts = relative.split(separator: "/")
            guard parts.contains(where: { $0.caseInsensitiveCompare(component) == .orderedSame }) else { return nil }
        }

        if let minAgeDays {
            guard let modified else { return nil }
            guard now.timeIntervalSince(modified) > Double(minAgeDays) * 86_400 else { return nil }
        }

        return category
    }
}

public struct JunkCatalog: Sendable {
    public static let shared = JunkCatalog()

    public let home: URL
    public let rules: [JunkRule]
    public let maxStoredItemsPerCategory: Int

    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        extraRules: [JunkRule] = [],
        maxStoredItemsPerCategory: Int = 3_000
    ) {
        let home = home.standardizedFileURL
        let h = home.path
        self.home = home
        self.maxStoredItemsPerCategory = maxStoredItemsPerCategory

        var rules: [JunkRule] = [
            // Caches stay caches wherever they live.
            JunkRule(prefix: h + "/Library/Caches", category: .applicationCaches),
            JunkRule(prefix: h + "/Library/Containers", category: .applicationCaches, component: "Caches"),
            JunkRule(prefix: h + "/Library/Application Support", category: .applicationCaches, component: "Cache"),
            JunkRule(prefix: h + "/Library/Application Support", category: .applicationCaches, component: "Caches"),

            // Diagnostics.
            JunkRule(prefix: h + "/Library/Application Support/CrashReporter", category: .logs),
            JunkRule(prefix: h + "/Library/Logs", category: .logs),

            // Build products and package-manager stores.
            JunkRule(prefix: h + "/Library/Developer/Xcode/DerivedData", category: .developerJunk),
            JunkRule(prefix: h + "/Library/Developer/Xcode/iOS DeviceSupport", category: .developerJunk),
            JunkRule(prefix: h + "/Library/Developer/Xcode/UserData/Previews", category: .developerJunk),
            JunkRule(prefix: h + "/Library/Developer/CoreSimulator/Caches", category: .developerJunk),
            JunkRule(prefix: h + "/.npm/_cacache", category: .developerJunk),
            JunkRule(prefix: h + "/.yarn/cache", category: .developerJunk),
            JunkRule(prefix: h + "/.cache", category: .developerJunk),
            JunkRule(prefix: h + "/.gradle/caches", category: .developerJunk),
            JunkRule(prefix: h + "/Library/pnpm/store", category: .developerJunk),

            // Window state for apps that have not run in a while.
            JunkRule(prefix: h + "/Library/Saved Application State", category: .appSupport, minAgeDays: 30),

            // Installers people forget about.
            JunkRule(
                prefix: h + "/Downloads",
                category: .installers,
                minAgeDays: 7,
                extensions: ["dmg", "pkg", "mpkg", "xip", "iso"]
            ),

            // System-wide caches and temporary files.
            JunkRule(prefix: "/Library/Caches", category: .applicationCaches),
            JunkRule(prefix: "/Library/Logs", category: .logs),
            JunkRule(prefix: "/private/tmp", category: .temporaryFiles, minAgeDays: 1),
            JunkRule(prefix: "/private/var/tmp", category: .temporaryFiles, minAgeDays: 1),
            JunkRule(prefix: "/private/var/log", category: .logs, minAgeDays: 1),
        ]

        rules.append(contentsOf: extraRules)
        self.rules = rules
    }

    public func classification(forPath path: String, modified: Date?, now: Date = Date()) -> JunkCategory? {
        let path = URL(fileURLWithPath: path).standardizedFileURL.path
        for rule in rules {
            if let category = rule.match(path: path, modified: modified, now: now) {
                return category
            }
        }
        return nil
    }

    public func classification(for url: URL, modified: Date?, now: Date = Date()) -> JunkCategory? {
        classification(forPath: url.standardizedFileURL.path, modified: modified, now: now)
    }
}
