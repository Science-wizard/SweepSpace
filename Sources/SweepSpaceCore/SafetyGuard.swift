import Foundation

public enum SafetyVerdict: Equatable, Sendable {
    case allowed
    case protected(String)

    public var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }

    public var reason: String? {
        if case let .protected(reason) = self { return reason }
        return nil
    }
}

/// Decides what SweepSpace will never move to the Trash.
///
/// The rule is deliberately blunt: system roots, application bundles, anything
/// that contains protected data, and the home folder itself are off limits.
public struct SafetyGuard: Sendable {
    public static let shared = SafetyGuard()

    private let home: String
    private let blockedRoots: [String]
    private let allowedExceptions: [String]
    private let sensitivePaths: [String]

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let homePath = home.standardizedFileURL.path
        self.home = homePath
        self.blockedRoots = [
            "/System", "/usr", "/bin", "/sbin", "/etc", "/var", "/private",
            "/Library", "/Applications", "/Volumes", "/Developer", "/opt",
            "/cores", "/.vol", "/Network", homePath + "/Library",
        ]
        self.allowedExceptions = [
            "/private/tmp",
            "/private/var/tmp",
            "/private/var/log",
            "/private/var/folders",
            "/var/tmp",
            "/var/log",
            "/var/folders",
            "/Library/Caches",
            "/Library/Logs",
            homePath + "/Library/Caches",
            homePath + "/Library/Logs",
            homePath + "/Library/Developer",
            homePath + "/Library/Containers",
            homePath + "/Library/Application Support",
            homePath + "/Library/Saved Application State",
        ]
        self.sensitivePaths = [
            homePath + "/Library/Keychains",
            homePath + "/Library/Accounts",
            homePath + "/Library/Mail",
            homePath + "/Library/Messages",
            homePath + "/Library/Safari",
            homePath + "/Library/Mobile Documents",
            homePath + "/Library/CloudStorage",
            homePath + "/Library/Application Support/MobileSync",
            homePath + "/Library/Application Support/AddressBook",
            homePath + "/.ssh",
            homePath + "/.gnupg",
            homePath + "/.aws",
        ]
    }

    public func verdict(for url: URL) -> SafetyVerdict {
        let path = url.standardizedFileURL.path

        if path.isEmpty || path == "/" {
            return .protected("The root of the file system can never be cleared.")
        }
        if path == home {
            return .protected("Your home folder holds everything else, so SweepSpace leaves it alone.")
        }
        if path.lowercased().contains(".app/contents") {
            return .protected("Files inside an application belong to that app. Uninstall it from Finder instead.")
        }
        if path.lowercased().hasSuffix(".photoslibrary")
            || path.lowercased().contains(".photoslibrary/") {
            return .protected("A Photos library holds irreplaceable originals.")
        }
        if path.hasPrefix("/Volumes/.timemachine") {
            return .protected("Time Machine backups are your safety net.")
        }
        if (path as NSString).lastPathComponent == ".git" {
            return .protected("Repositories hold work that is not in Git yet.")
        }

        if isInsideBlockedRoot(path) && !isExcepted(path) {
            return .protected("This is part of macOS itself.")
        }

        for sensitive in sensitivePaths where path == sensitive || path.hasPrefix(sensitive + "/") {
            return .protected("This folder holds personal or protected data.")
        }

        // Never allow a folder that contains something protected.
        for protected in blockedRoots + sensitivePaths where protected.hasPrefix(path + "/") {
            if isExcepted(protected) { continue }
            return .protected("This folder contains protected data, so clearing it would take more than junk.")
        }

        return .allowed
    }

    public func isProtected(_ url: URL) -> Bool {
        !verdict(for: url).isAllowed
    }

    private func isInsideBlockedRoot(_ path: String) -> Bool {
        blockedRoots.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    private func isExcepted(_ path: String) -> Bool {
        allowedExceptions.contains { path == $0 || path.hasPrefix($0 + "/") }
    }
}
