import Foundation

public enum LoginItem {
    public static let defaultAppliedKey = "loginItemDefaultApplied"

    public enum Status: Equatable, Sendable {
        case notRegistered
        case enabled
        case requiresApproval
        case notFound
    }

    public enum Action: Equatable, Sendable {
        case register
        case markHandled
        case skip
    }

    public static func isInstalledApp(_ bundleURL: URL, home: URL) -> Bool {
        let resolved = bundleURL.standardizedFileURL.resolvingSymlinksInPath()
        let path = resolved.path
        guard path.hasSuffix(".app"), !path.contains("/AppTranslocation/") else { return false }
        let parent = resolved.deletingLastPathComponent().path
        guard !parent.contains(".app/"), !parent.hasSuffix(".app") else { return false }
        let userApps = home.appendingPathComponent("Applications").standardizedFileURL.resolvingSymlinksInPath().path
        return path.hasPrefix("/Applications/") || path.hasPrefix(userApps + "/")
    }

    public static func onLaunch(bundleURL: URL, home: URL, alreadyApplied: Bool, status: Status) -> Action {
        guard !alreadyApplied, isInstalledApp(bundleURL, home: home) else { return .skip }
        switch status {
        // macOS returns .notFound before an app has a Background Task Management record.
        case .notRegistered, .notFound: return .register
        case .enabled, .requiresApproval: return .markHandled
        }
    }
}
