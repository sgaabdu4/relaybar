import Foundation

public struct Window: Equatable, Sendable {
    public let used: Double
    public let resetsAt: Date?

    public init(used: Double, resetsAt: Date?) {
        self.used = used
        self.resetsAt = resetsAt
    }

    public var left: Int {
        if let resetsAt, resetsAt < Date() { return 100 }
        return max(0, 100 - Int(used.rounded()))
    }

    public static func barWindows(session: Window?, weekly: Window?, weeklyOnly: Bool) -> [Window] {
        (weeklyOnly ? [weekly] : [session, weekly]).compactMap { $0 }
    }
}

public struct QuotaBucket: Equatable, Sendable {
    public let label: String
    public let window: Window

    public init(label: String, window: Window) {
        self.label = label
        self.window = window
    }
}

public enum FetchResult: Equatable, Sendable {
    case ok(session: Window?, weekly: Window?, extras: [QuotaBucket] = [])
    case expired
    case rateLimited(retryAfter: TimeInterval?)
    case failed
}

public enum AntigravityAPI {
    public static let loadCodeAssistURLs = [
        "https://cloudcode-pa.googleapis.com/v1internal:loadCodeAssist",
        "https://daily-cloudcode-pa.googleapis.com/v1internal:loadCodeAssist",
    ]
    public static let quotaSummaryURLs = [
        "https://daily-cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary",
        "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary",
    ]
    public static let loadCodeAssistBody =
        #"{"metadata":{"ideType":"ANTIGRAVITY","platform":"PLATFORM_UNSPECIFIED","pluginType":"GEMINI"}}"#

    public static var userAgent: String {
        #if arch(arm64)
            let arch = "arm64"
        #else
            let arch = "amd64"
        #endif
        return "antigravity/cli/2.24.0 (aidev_client; os_type=darwin; arch=\(arch))"
    }

    public static func headers(token: String) -> [String: String] {
        [
            "Accept": "application/json",
            "Content-Type": "application/json",
            "Authorization": "Bearer \(token)",
            "User-Agent": userAgent,
        ]
    }

    public static func quotaSummaryBody(project: String?) -> String {
        guard let project, !project.isEmpty,
            let data = try? JSONSerialization.data(withJSONObject: ["project": project])
        else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    public static func fetchQuota(
        token: String,
        send: (_ url: String, _ headers: [String: String], _ body: String) async -> (status: Int, retryAfter: String?, body: Data)?
    ) async -> FetchResult {
        await fetchQuotaCheck(token: token, minLeft: PoolOrder.lowPercent, send: send).result
    }

    static func fetchQuotaCheck(
        token: String,
        minLeft: Int,
        send: (_ url: String, _ headers: [String: String], _ body: String) async -> (status: Int, retryAfter: String?, body: Data)?
    ) async -> (result: FetchResult, hasFreshQuota: Bool) {
        let requestHeaders = headers(token: token)
        var project: String?
        for url in loadCodeAssistURLs {
            guard let response = await send(url, requestHeaders, loadCodeAssistBody) else { continue }
            if response.status == 401 || response.status == 403 { return (.expired, false) }
            if (200..<300).contains(response.status) {
                project = UsageParser.antigravityProject(response.body)
                break
            }
        }
        let body = quotaSummaryBody(project: project)
        var bodies: [Data] = []
        var authFailed = false
        var limitedRetry: TimeInterval?
        var wasLimited = false
        for (index, url) in quotaSummaryURLs.enumerated() {
            guard let response = await send(url, requestHeaders, body) else { continue }
            if (200..<300).contains(response.status) {
                bodies.append(response.body)
                if index == 0, UsageParser.isCompleteAntigravitySummary(response.body) { break }
            } else if response.status == 401 || response.status == 403 {
                authFailed = true
            } else if response.status == 429 {
                wasLimited = true
                if limitedRetry == nil {
                    limitedRetry = response.retryAfter.flatMap(TimeInterval.init).flatMap { $0 > 0 ? $0 : nil }
                }
            }
        }
        if !bodies.isEmpty {
            return (
                UsageParser.antigravityQuotaSummary(bodies),
                UsageParser.antigravityHasFreshQuota(bodies, minLeft: minLeft)
            )
        }
        if authFailed { return (.expired, false) }
        if wasLimited { return (.rateLimited(retryAfter: limitedRetry), false) }
        return (.failed, false)
    }

    public static func findAgy(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String? {
        let candidates = [
            home.appendingPathComponent(".local/bin/agy").path,
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

public enum Fetch {
    private static let http = URLSession(configuration: .ephemeral)

    public static func claude(service: String) async -> FetchResult {
        var login = await logins.get(service)
        if login == nil || login.map({ $0.expiresAt < Date().addingTimeInterval(60) }) == true {
            login = await Task.detached(operation: { keychainLogin(service) }).value
            await logins.set(service, login)
        }
        guard let token = login?.token, let expiresAt = login?.expiresAt else { return .failed }
        guard expiresAt > Date() else { return .expired }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        let result = await get(request, parse: UsageParser.claude)
        if result == .expired { await logins.set(service, nil) }
        return result
    }

    public static func codex(authFile: URL) async -> FetchResult {
        guard let data = try? Data(contentsOf: authFile),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tokens = root["tokens"] as? [String: Any],
            let token = tokens["access_token"] as? String
        else { return .failed }
        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let accountID = tokens["account_id"] as? String {
            request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        }
        return await get(request, parse: UsageParser.codex)
    }

    public static func antigravity(
        authFile: URL?, http: HTTPClient? = nil, run: CommandRunner? = nil, agyPath: String? = nil
    ) async -> FetchResult {
        if let authFile {
            guard let login = antigravityLogin(authFile) else { return .failed }
            guard login.expiresAt > Date() else { return .expired }
            return await AntigravityAPI.fetchQuota(token: login.token) { urlString, headers, body in
                guard let url = URL(string: urlString) else { return nil }
                if let http {
                    guard let response = await http(HTTPRequest("POST", url, headers: headers, body: Data(body.utf8))) else { return nil }
                    return (response.status, nil, response.body)
                }
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.httpBody = Data(body.utf8)
                request.timeoutInterval = 20
                for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
                guard let (data, response) = try? await Self.http.data(for: request), let httpResponse = response as? HTTPURLResponse
                else { return nil }
                return (httpResponse.statusCode, httpResponse.value(forHTTPHeaderField: "Retry-After"), data)
            }
        }
        guard let binary = agyPath ?? AntigravityAPI.findAgy() else { return .failed }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("relaybar-agy-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let command = Command(
            binary, ["-p", "/usage", "--output-format", "json"],
            environment: ["AGY_CLI_DISABLE_AUTO_UPDATE": "true"], limit: 30, directory: temp)
        let runner = run ?? PoolProcess.run
        let result = await Task.detached { runner(command) }.value
        if !result.succeeded {
            if UsageParser.isAntigravityAuthFailure(result.error + "\n" + result.output) { return .expired }
            return .failed
        }
        return UsageParser.antigravityCLI(Data(result.output.utf8))
    }

    static func antigravityLogin(_ authFile: URL) -> Login? {
        guard let data = try? Data(contentsOf: authFile),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let container = (root["token"] as? [String: Any]) ?? root
        guard let token = (container["access_token"] as? String) ?? (container["accessToken"] as? String), !token.isEmpty else {
            return nil
        }
        let expiresAt: Date
        if let ms = (container["expiry_date"] as? NSNumber)?.doubleValue ?? (container["expiresAt"] as? NSNumber)?.doubleValue {
            expiresAt = Date(timeIntervalSince1970: ms > 1_000_000_000_000 ? ms / 1000 : ms)
        } else if let parsed = UsageParser.isoDate(container["expiry"]) {
            expiresAt = parsed
        } else {
            expiresAt = .distantFuture
        }
        return Login(token: token, expiresAt: expiresAt)
    }

    public static func newestCodexLog(in folder: URL) -> FetchResult? {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let newest = files.filter { $0.pathExtension == "jsonl" }.max { modified($0) < modified($1) }
        return newest.flatMap(codexLog)
    }

    private static func modified(_ file: URL) -> Date {
        (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    public static func codexLog(_ file: URL) -> FetchResult? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > 65_536 ? size - 65_536 : 0)
        return (try? handle.readToEnd()).flatMap(UsageParser.codexLog)
    }

    private static func get(_ request: URLRequest, parse: ([String: Any]) -> FetchResult) async -> FetchResult {
        var request = request
        request.timeoutInterval = 20
        request.setValue("Relaybar/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await http.data(for: request), let http = response as? HTTPURLResponse else {
            return .failed
        }
        return UsageParser.response(
            status: http.statusCode, body: data, retryAfter: http.value(forHTTPHeaderField: "Retry-After"), parse: parse)
    }

    private static let logins = LoginCache()

    private static func keychainLogin(_ service: String) -> Login? {
        guard let secret = keychainSecret(service),
            let oauth = (try? JSONSerialization.jsonObject(with: secret) as? [String: Any])?["claudeAiOauth"] as? [String: Any],
            let token = oauth["accessToken"] as? String
        else { return nil }
        let expiresAt = (oauth["expiresAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        return Login(token: token, expiresAt: expiresAt ?? .distantFuture)
    }

    // Claude Code writes these items with /usr/bin/security, so reading through it avoids a Keychain prompt.
    private static func keychainSecret(_ service: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", service, "-w"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
}

public enum UsageParser {
    public static func response(
        status: Int, body: Data, retryAfter: String?, parse: ([String: Any]) -> FetchResult
    ) -> FetchResult {
        switch status {
        case 200:
            guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return .failed }
            return parse(json)
        case 401, 403:
            return .expired
        case 429:
            return .rateLimited(retryAfter: retryAfter.flatMap(TimeInterval.init).flatMap { $0 > 0 ? $0 : nil })
        default:
            return .failed
        }
    }

    public static func claude(_ json: [String: Any]) -> FetchResult {
        let limits = json["limits"] as? [[String: Any]] ?? []
        func window(_ kind: String, legacy: String) -> Window? {
            if let limit = limits.first(where: { $0["kind"] as? String == kind }),
                let percent = (limit["percent"] as? NSNumber)?.doubleValue
            {
                return Window(used: percent, resetsAt: isoDate(limit["resets_at"]))
            }
            if let limit = json[legacy] as? [String: Any], let percent = (limit["utilization"] as? NSNumber)?.doubleValue {
                return Window(used: percent, resetsAt: isoDate(limit["resets_at"]))
            }
            return nil
        }
        return .ok(session: window("session", legacy: "five_hour"), weekly: window("weekly_all", legacy: "seven_day"))
    }

    public static func claudeHasFreshQuota(_ json: [String: Any], minLeft: Int) -> Bool {
        var windows: [Window] = []
        for limit in json["limits"] as? [[String: Any]] ?? [] {
            if let percent = (limit["percent"] as? NSNumber)?.doubleValue {
                windows.append(Window(used: percent, resetsAt: isoDate(limit["resets_at"])))
            }
        }
        for value in json.values {
            guard let limit = value as? [String: Any], let percent = (limit["utilization"] as? NSNumber)?.doubleValue else { continue }
            windows.append(Window(used: percent, resetsAt: isoDate(limit["resets_at"])))
        }
        return !windows.isEmpty && windows.allSatisfy { $0.left >= minLeft }
    }

    public static func codex(_ json: [String: Any]) -> FetchResult {
        let limits = json["rate_limit"] as? [String: Any] ?? [:]
        return split(
            ["primary_window", "secondary_window"].compactMap { limits[$0] as? [String: Any] },
            used: "used_percent", reset: "reset_at", length: { ($0["limit_window_seconds"] as? NSNumber)?.doubleValue ?? 604_800 })
    }

    public static func codexHasFreshQuota(_ json: [String: Any], minLeft: Int) -> Bool {
        var limitObjects: [[String: Any]] = []
        for key in ["rate_limit", "rateLimit", "code_review_rate_limit", "codeReviewRateLimit"] {
            if let object = json[key] as? [String: Any] { limitObjects.append(object) }
        }
        for key in ["additional_rate_limits", "additionalRateLimits"] {
            if let list = json[key] as? [[String: Any]] {
                for item in list {
                    limitObjects.append((item["rate_limit"] as? [String: Any]) ?? (item["rateLimit"] as? [String: Any]) ?? item)
                }
            } else if let map = json[key] as? [String: Any] {
                for value in map.values {
                    guard let item = value as? [String: Any] else { continue }
                    limitObjects.append((item["rate_limit"] as? [String: Any]) ?? (item["rateLimit"] as? [String: Any]) ?? item)
                }
            }
        }
        var windows: [Window] = []
        for limits in limitObjects {
            if limits["allowed"] as? Bool == false || limits["limit_reached"] as? Bool == true
                || limits["limitReached"] as? Bool == true
            {
                return false
            }
            for key in ["primary_window", "secondary_window", "primaryWindow", "secondaryWindow"] {
                guard let entry = limits[key] as? [String: Any],
                    let percent = (entry["used_percent"] as? NSNumber)?.doubleValue
                        ?? (entry["usedPercent"] as? NSNumber)?.doubleValue
                else { continue }
                let resetsAt = ((entry["reset_at"] as? NSNumber) ?? (entry["resetAt"] as? NSNumber))
                    .map { Date(timeIntervalSince1970: $0.doubleValue) }
                windows.append(Window(used: percent, resetsAt: resetsAt))
            }
        }
        if let modelUsage = json["model_usage"] as? [String: Any] {
            for value in modelUsage.values {
                if let entry = value as? [String: Any], entry["available"] as? Bool == false { return false }
            }
        }
        return !windows.isEmpty && windows.allSatisfy { $0.left >= minLeft }
    }

    public static func codexLog(_ data: Data) -> FetchResult? {
        let marker = Data("\"rate_limits\"".utf8)
        for line in data.split(separator: UInt8(ascii: "\n")).reversed() where line.range(of: marker) != nil {
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                let limits = (entry["payload"] as? [String: Any])?["rate_limits"] as? [String: Any],
                (limits["limit_id"] as? String ?? "codex") == "codex"
            else { continue }
            let result = split(
                ["primary", "secondary"].compactMap { limits[$0] as? [String: Any] },
                used: "used_percent", reset: "resets_at",
                length: { (($0["window_minutes"] as? NSNumber)?.doubleValue ?? 10_080) * 60 })
            if result != .ok(session: nil, weekly: nil) { return result }
        }
        return nil
    }

    private static func split(
        _ entries: [[String: Any]], used: String, reset: String, length: ([String: Any]) -> Double
    ) -> FetchResult {
        let windows: [(seconds: Double, window: Window)] = entries.compactMap { entry in
            guard let percent = (entry[used] as? NSNumber)?.doubleValue else { return nil }
            let resetsAt = (entry[reset] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            return (length(entry), Window(used: percent, resetsAt: resetsAt))
        }
        return .ok(
            session: windows.first { $0.seconds <= 6 * 3600 }?.window,
            weekly: windows.first { $0.seconds > 6 * 3600 }?.window)
    }

    public static func antigravityProject(_ data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let project = root["cloudaicompanionProject"] as? String, !project.isEmpty
        else { return nil }
        return project
    }

    private static let antigravityStandardIDs: Set<String> = ["gemini-5h", "gemini-weekly", "3p-5h", "3p-weekly"]
    private static let antigravityArgonGroup = "Gemini 4 Argon"

    public static func isCompleteAntigravitySummary(_ data: Data) -> Bool {
        guard let groups = antigravityGroups(data) else { return false }
        let ids = Set(
            groups.filter { groupName($0) != antigravityArgonGroup }.flatMap { $0["buckets"] as? [[String: Any]] ?? [] }
                .compactMap { bucket -> String? in
                    guard bucket["disabled"] as? Bool != true, let fraction = bucketFraction(bucket), fraction.isFinite else { return nil }
                    return bucketID(bucket)
                })
        return antigravityStandardIDs.isSubset(of: ids)
    }

    public static func antigravityQuotaSummary(_ bodies: [Data]) -> FetchResult {
        let groupLists = bodies.compactMap(antigravityGroups)
        guard !groupLists.isEmpty else { return .failed }
        var pooled: [String: Window] = [:]
        for group in groupLists.joined() where groupName(group) != antigravityArgonGroup {
            for bucket in group["buckets"] as? [[String: Any]] ?? [] {
                guard let id = bucketID(bucket), antigravityStandardIDs.contains(id), pooled[id] == nil,
                    let window = antigravityWindow(bucket)
                else { continue }
                pooled[id] = window
            }
        }
        let argon = groupLists.lazy.compactMap(antigravityArgonWindow).first
        var extras: [QuotaBucket] = []
        if let argon { extras.append(QuotaBucket(label: "Argon", window: argon)) }
        if let thirdPartySession = pooled["3p-5h"] { extras.append(QuotaBucket(label: "3p 5h", window: thirdPartySession)) }
        if let thirdPartyWeekly = pooled["3p-weekly"] { extras.append(QuotaBucket(label: "3p 7d", window: thirdPartyWeekly)) }
        let session = pooled["gemini-5h"]
        let weekly = pooled["gemini-weekly"]
        guard session != nil || weekly != nil || !extras.isEmpty else { return .failed }
        return .ok(session: session, weekly: weekly, extras: extras)
    }

    public static func antigravityHasFreshQuota(_ bodies: [Data], minLeft: Int) -> Bool {
        let groupLists = bodies.compactMap(antigravityGroups)
        guard !groupLists.isEmpty else { return false }
        var windows: [Window] = []
        for group in groupLists.joined() {
            for bucket in group["buckets"] as? [[String: Any]] ?? [] {
                if let window = antigravityWindow(bucket) { windows.append(window) }
            }
        }
        return !windows.isEmpty && windows.allSatisfy { $0.left >= minLeft }
    }

    public static func isAntigravityAuthFailure(_ text: String) -> Bool {
        let lower = text.lowercased()
        let markers = [
            "unauthenticated", "not authenticated", "sign in", "unauthorized", "login required", "re-authenticate", "invalid_grant",
        ]
        return markers.contains { lower.contains($0) }
    }

    public static func antigravityCLI(_ data: Data) -> FetchResult {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .failed }
        if (root["status"] as? String) != "SUCCESS" {
            let text = [root["error"] as? String, root["message"] as? String].compactMap { $0 }.joined(separator: " ")
            return isAntigravityAuthFailure(text) ? .expired : .failed
        }
        return antigravityQuotaSummary([data])
    }

    private static func antigravityGroups(_ data: Data) -> [[String: Any]]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let groups = (root["response"] as? [String: Any])?["groups"] as? [[String: Any]] { return groups }
        if let groups = root["groups"] as? [[String: Any]] { return groups }
        if let command = root["command"] as? [String: Any],
            let commandData = command["data"] as? [String: Any],
            let groups = commandData["groups"] as? [[String: Any]]
        {
            return groups
        }
        return nil
    }

    private static func antigravityArgonWindow(_ groups: [[String: Any]]) -> Window? {
        let weekly = groups.filter { groupName($0) == antigravityArgonGroup }
            .flatMap { $0["buckets"] as? [[String: Any]] ?? [] }
            .filter { ($0["window"] as? String) == "weekly" }
        guard weekly.count == 1, let bucket = weekly.first,
            let id = bucketID(bucket), !id.isEmpty, !antigravityStandardIDs.contains(id)
        else { return nil }
        return antigravityWindow(bucket)
    }

    private static func antigravityWindow(_ bucket: [String: Any]) -> Window? {
        guard bucket["disabled"] as? Bool != true, let fraction = bucketFraction(bucket), fraction.isFinite else { return nil }
        let clamped = max(0, min(1, fraction))
        return Window(used: (1 - clamped) * 100, resetsAt: isoDate(bucket["resetTime"] ?? bucket["reset_time"]))
    }

    private static func groupName(_ group: [String: Any]) -> String {
        (group["displayName"] as? String) ?? (group["name"] as? String) ?? ""
    }

    private static func bucketID(_ bucket: [String: Any]) -> String? {
        (bucket["bucketId"] as? String) ?? (bucket["id"] as? String)
    }

    private static func bucketFraction(_ bucket: [String: Any]) -> Double? {
        (bucket["remainingFraction"] as? NSNumber)?.doubleValue ?? (bucket["remaining_fraction"] as? NSNumber)?.doubleValue
    }

    static func isoDate(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        let trimmed = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: trimmed)
    }
}

struct Login: Sendable {
    let token: String
    let expiresAt: Date
}

actor LoginCache {
    private var logins: [String: Login] = [:]

    func get(_ service: String) -> Login? { logins[service] }

    func set(_ service: String, _ login: Login?) { logins[service] = login }
}
