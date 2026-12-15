import Foundation
import RelaybarCore
import Sentry

@MainActor
enum CrashReports {
    static let enabledKey = "sendCrashReports"

    static var dsn: String? {
        (Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    static func start(hosts: [String]) {
        guard let dsn, enabled else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let privacy = CrashPrivacy(
            home: home, names: [NSUserName(), NSFullUserName(), Host.current().localizedName ?? ""] + hosts)
        let info = Bundle.main.infoDictionary ?? [:]
        SentrySDK.start { options in
            options.dsn = dsn
            options.environment = info["SentryEnvironment"] as? String ?? "production"
            options.releaseName = "relaybar@" + (info["CFBundleShortVersionString"] as? String ?? "0")
            options.sendDefaultPii = false
            options.maxBreadcrumbs = 0
            options.enableAutoBreadcrumbTracking = false
            options.enableNetworkBreadcrumbs = false
            options.enableNetworkTracking = false
            options.enableCaptureFailedRequests = false
            options.enableAutoPerformanceTracing = false
            options.enableAutoSessionTracking = false
            options.enableAppHangTracking = false
            options.enableFileIOTracing = false
            options.enableCoreDataTracing = false
            options.enableSwizzling = false
            options.enableMetricKit = false
            options.enableLogs = false
            options.beforeSend = { event in clean(event, privacy) }
        }
    }

    static func set(_ on: Bool, hosts: [String]) {
        UserDefaults.standard.set(on, forKey: enabledKey)
        if on { start(hosts: hosts) } else { SentrySDK.close() }
    }

    nonisolated static func clean(_ event: Event, _ privacy: CrashPrivacy) -> Event {
        event.user = nil
        event.serverName = nil
        event.request = nil
        event.breadcrumbs = nil
        event.extra = nil
        if let message = event.message { event.message = SentryMessage(formatted: privacy.scrub(message.formatted)) }
        for exception in event.exceptions ?? [] {
            exception.value = exception.value.map(privacy.scrub)
            for frame in exception.stacktrace?.frames ?? [] { frame.package = frame.package.map(privacy.scrub) }
        }
        for thread in event.threads ?? [] {
            for frame in thread.stacktrace?.frames ?? [] { frame.package = frame.package.map(privacy.scrub) }
        }
        for image in event.debugMeta ?? [] { image.codeFile = image.codeFile.map(privacy.scrub) }
        if let device = event.context?["device"] {
            event.context?["device"] = device.filter { ["family", "arch"].contains($0.key) }
        }
        event.context?["app"]?["device_app_hash"] = nil
        return event
    }
}
