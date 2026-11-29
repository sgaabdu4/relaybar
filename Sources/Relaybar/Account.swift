import Foundation
import RelaybarCore

@MainActor
final class Account {
    let id: String
    let provider: AccountInfo.Source
    let label: String
    private let defaultTag: String
    private let defaultTint: Tint

    private(set) var session: Window?
    private(set) var weekly: Window?
    private(set) var extras: [QuotaBucket] = []
    private(set) var stale = false
    private(set) var pooled = false
    private(set) var lastFetch = Date.distantPast
    var refreshQueued = false
    private var retryAt = Date.distantPast
    private var backoff: TimeInterval = 120

    init(_ info: AccountInfo, defaultTint: Tint) {
        self.id = info.id
        self.provider = info.source
        self.label = info.label
        self.defaultTag = info.defaultTag
        self.defaultTint = defaultTint
        if let saved = UserDefaults.standard.array(forKey: "usage:" + id) as? [Double], saved.count == 4 {
            session = Self.window(saved, 0)
            weekly = Self.window(saved, 2)
        }
        if let savedExtras = UserDefaults.standard.array(forKey: "extras:" + id) as? [[String: Any]] {
            extras = savedExtras.compactMap { entry in
                guard let label = entry["label"] as? String, let used = (entry["used"] as? NSNumber)?.doubleValue else { return nil }
                let reset = (entry["reset"] as? NSNumber)?.doubleValue ?? 0
                return QuotaBucket(label: label, window: Window(used: used, resetsAt: reset > 0 ? Date(timeIntervalSince1970: reset) : nil))
            }
        }
    }

    private static func window(_ saved: [Double], _ index: Int) -> Window? {
        guard saved[index] >= 0 else { return nil }
        return Window(used: saved[index], resetsAt: saved[index + 1] > 0 ? Date(timeIntervalSince1970: saved[index + 1]) : nil)
    }

    var kind: PoolKind { provider.kind }

    var isClaude: Bool { kind == .claude }

    var watchPath: String {
        let sub: String =
            switch kind {
            case .claude: "projects"
            case .codex: "sessions"
            case .antigravity: "antigravity-cli"
            }
        let path = id + "/" + sub
        return FileManager.default.fileExists(atPath: path) ? path : id
    }

    var tag: String {
        get { UserDefaults.standard.string(forKey: "tag:" + id) ?? defaultTag }
        set { UserDefaults.standard.set(newValue, forKey: "tag:" + id) }
    }

    var menuName: String { tag.isEmpty ? kind.displayName : tag }

    var tint: Tint {
        get { UserDefaults.standard.string(forKey: "color:" + id).flatMap(Tint.init(rawValue:)) ?? defaultTint }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "color:" + id) }
    }

    var weeklyOnly: Bool {
        get { UserDefaults.standard.bool(forKey: "weeklyOnly:" + id) }
        set { UserDefaults.standard.set(newValue, forKey: "weeklyOnly:" + id) }
    }

    func usePool(_ state: MemberState?) {
        pooled = state != nil
        switch state {
        case .active(let session, let weekly, let extras): apply(.ok(session: session, weekly: weekly, extras: extras))
        case .paused, .signedOut, .unavailable: stale = false
        case nil: break
        }
    }

    func refresh() async {
        guard !pooled, Date() >= retryAt else { return }
        lastFetch = Date()
        let result: FetchResult
        switch provider {
        case .claude(let service): result = await Fetch.claude(service: service)
        case .codex(let authFile): result = await Fetch.codex(authFile: authFile)
        case .antigravity(let authFile): result = await Fetch.antigravity(authFile: authFile)
        }
        guard !pooled else { return }
        apply(result)
    }

    func apply(_ result: FetchResult) {
        switch result {
        case .ok(let session, let weekly, let extras):
            self.session = session
            self.weekly = weekly
            self.extras = extras
            let saved = [session, weekly].flatMap { window -> [Double] in
                [window?.used ?? -1, window?.resetsAt?.timeIntervalSince1970 ?? 0]
            }
            UserDefaults.standard.set(saved, forKey: "usage:" + id)
            let savedExtras = extras.map { bucket -> [String: Any] in
                ["label": bucket.label, "used": bucket.window.used, "reset": bucket.window.resetsAt?.timeIntervalSince1970 ?? 0]
            }
            UserDefaults.standard.set(savedExtras, forKey: "extras:" + id)
            stale = false
            backoff = 120
        case .expired:
            stale = true
        case .rateLimited(let retryAfter):
            retryAt = Date().addingTimeInterval(retryAfter ?? backoff)
            backoff = min(backoff * 2, 900)
        case .failed:
            break
        }
    }

    static func discover() -> [Account] {
        var claudeCount = 0
        var antigravityCount = 0
        return AccountScanner.scan(home: FileManager.default.homeDirectoryForCurrentUser).map { info in
            switch info.source {
            case .claude:
                defer { claudeCount += 1 }
                return Account(info, defaultTint: Tint.palette[claudeCount % Tint.palette.count])
            case .codex:
                return Account(info, defaultTint: .plain)
            case .antigravity:
                defer { antigravityCount += 1 }
                return Account(info, defaultTint: Tint.palette[(antigravityCount + 1) % Tint.palette.count])
            }
        }
    }
}
