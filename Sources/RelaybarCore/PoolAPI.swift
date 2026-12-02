import Foundation

public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var url: URL
    public var headers: [String: String]
    public var body: Data?

    public init(_ method: String = "GET", _ url: URL, headers: [String: String] = [:], body: Data? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    public var body: Data

    public init(status: Int, body: Data = Data()) {
        self.status = status
        self.body = body
    }
}

public typealias HTTPClient = @Sendable (HTTPRequest) async -> HTTPResponse?

public enum PoolHTTP {
    private static let session = URLSession(configuration: .ephemeral)

    public static let live: HTTPClient = { request in
        var built = URLRequest(url: request.url)
        built.httpMethod = request.method
        built.httpBody = request.body
        built.timeoutInterval = 20
        for (name, value) in request.headers { built.setValue(value, forHTTPHeaderField: name) }
        guard let (data, response) = try? await session.data(for: built), let http = response as? HTTPURLResponse else { return nil }
        return HTTPResponse(status: http.statusCode, body: data)
    }
}

public enum PoolKind: String, Codable, Sendable, CaseIterable {
    case claude
    case codex
    case antigravity

    public var displayName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }

    public var callbackPort: UInt16 {
        switch self {
        case .claude: 54545
        case .codex: 1455
        case .antigravity: 51121
        }
    }

    public var callbackPath: String {
        switch self {
        case .claude: "/callback"
        case .codex: "/auth/callback"
        case .antigravity: "/oauth-callback"
        }
    }
}

public struct PoolCredential: Equatable, Sendable {
    public let name: String
    public let authIndex: String
    public let email: String
    public let kind: PoolKind
    public let disabled: Bool
    public let status: String
    public let modified: String
    public let priority: Int
    public let requiresSignIn: Bool?
    public let quotaBlocked: Bool
    public let credentialQuotaCooldown: Bool

    public init(
        name: String, authIndex: String, email: String, kind: PoolKind, disabled: Bool, status: String, modified: String = "",
        priority: Int = 0, requiresSignIn: Bool? = nil, quotaBlocked: Bool = false, credentialQuotaCooldown: Bool = false
    ) {
        self.name = name
        self.authIndex = authIndex
        self.email = email
        self.kind = kind
        self.disabled = disabled
        self.status = status
        self.modified = modified
        self.priority = priority
        self.requiresSignIn = requiresSignIn
        self.quotaBlocked = quotaBlocked
        self.credentialQuotaCooldown = credentialQuotaCooldown
    }

    func clearingQuotaCooldown() -> PoolCredential {
        PoolCredential(
            name: name, authIndex: authIndex, email: email, kind: kind, disabled: disabled, status: status, modified: modified,
            priority: priority, requiresSignIn: requiresSignIn, quotaBlocked: false, credentialQuotaCooldown: false)
    }

    public var needsSignIn: Bool {
        if requiresSignIn == true { return true }
        if status == "error" { return requiresSignIn == nil }
        return ["expired", "unauthorized", "invalid"].contains(status)
    }
}

public enum OAuthStatus: Equatable, Sendable {
    case wait
    case ok
    case error(String)
}

public enum PoolError: Error, Equatable, LocalizedError {
    case unreachable
    case rejected(Int)
    case badAnswer

    public var errorDescription: String? {
        switch self {
        case .unreachable: return "Relaybar cannot reach the helper. Check that it runs, then try again."
        case .rejected(let status): return "The helper refused the request (code \(status)). Try again."
        case .badAnswer: return "The helper gave an answer Relaybar does not understand. Update Relaybar, then try again."
        }
    }
}

public struct PoolManagement: Sendable {
    public let base: URL
    private let secret: String
    private let http: HTTPClient

    public init(base: URL = Pool.base, secret: String, http: @escaping HTTPClient) {
        self.base = base
        self.secret = secret
        self.http = http
    }

    private func call(
        _ method: String, _ path: String, query: [String: String] = [:], body: [String: Any]? = nil, signed: Bool = true
    ) async throws -> [String: Any] {
        var parts = URLComponents(url: base.appendingPathComponent("v8/management/" + path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        var headers: [String: String] = [:]
        if signed { headers["Authorization"] = "Bearer " + secret }
        var data: Data?
        if let body {
            headers["Content-Type"] = "application/json"
            data = try? JSONSerialization.data(withJSONObject: body)
        }
        guard let response = await http(HTTPRequest(method, parts.url!, headers: headers, body: data)) else { throw PoolError.unreachable }
        let json = (try? JSONSerialization.jsonObject(with: response.body)) as? [String: Any]
        guard (200..<300).contains(response.status) else {
            if path == "oauth/status", let json { return json }
            throw PoolError.rejected(response.status)
        }
        guard let json else { throw PoolError.badAnswer }
        return json
    }

    public func isUp() async -> Bool {
        let request = HTTPRequest("GET", base.appendingPathComponent("v1/models"))
        return await http(request)?.status == 401
    }

    public func modelsAnswer(accessKey: String) async -> Bool {
        let request = HTTPRequest("GET", base.appendingPathComponent("v1/models"), headers: ["Authorization": "Bearer " + accessKey])
        return await http(request)?.status == 200
    }

    public func credentials() async throws -> [PoolCredential] {
        let json = try await call("GET", "credentials")
        guard let files = json["files"] as? [[String: Any]] else { throw PoolError.badAnswer }
        return files.compactMap { file in
            guard let name = file["name"] as? String, let authIndex = file["auth_index"] as? String,
                let kind = (file["provider"] as? String).flatMap(PoolKind.init(rawValue:))
            else { return nil }
            let email = (file["email"] as? String) ?? (file["account"] as? String) ?? ""
            let cooldowns = file["cooldowns"] as? [[String: Any]] ?? []
            return PoolCredential(
                name: name, authIndex: authIndex, email: email, kind: kind, disabled: file["disabled"] as? Bool ?? false,
                status: file["status"] as? String ?? "", modified: file["modtime"] as? String ?? "",
                priority: (file["priority"] as? NSNumber)?.intValue ?? 0,
                requiresSignIn: file["requires_sign_in"] as? Bool,
                quotaBlocked: file["quota_blocked"] as? Bool ?? false,
                credentialQuotaCooldown: Self.isPureCredentialQuotaCooldown(cooldowns))
        }
    }

    private static func isPureCredentialQuotaCooldown(_ cooldowns: [[String: Any]]) -> Bool {
        let quotaReasons: Set<String> = ["credential_quota", "quota"]
        let credentialEntries = cooldowns.filter { $0["scope"] as? String == "credential" }
        guard credentialEntries.count == 1, let credential = credentialEntries.first,
            quotaReasons.contains(credential["reason"] as? String ?? "")
        else { return false }
        let credentialRetryAt = credential["retry_at"] as? String
        let credentialRemaining = (credential["remaining_seconds"] as? NSNumber)?.intValue
        return cooldowns.allSatisfy { entry in
            guard quotaReasons.contains(entry["reason"] as? String ?? "") else { return false }
            if let credentialRetryAt {
                return (entry["retry_at"] as? String) == credentialRetryAt
            }
            if let credentialRemaining {
                guard let entryRemaining = (entry["remaining_seconds"] as? NSNumber)?.intValue else { return false }
                return abs(entryRemaining - credentialRemaining) <= 1
            }
            return true
        }
    }

    public func setPaused(name: String, paused: Bool) async throws {
        _ = try await call("PATCH", "credentials/status", body: ["name": name, "disabled": paused])
    }

    public func setPriority(name: String, priority: Int) async throws {
        _ = try await call("PATCH", "credentials/fields", body: ["name": name, "priority": priority])
    }

    public func resetCooldown(authIndex: String) async throws {
        _ = try await call("POST", "routing/cooldown/reset", body: ["auth_index": authIndex])
    }

    public func signOut(name: String) async throws {
        _ = try await call("DELETE", "credentials", query: ["name": name])
    }

    public func usage(of credential: PoolCredential) async -> FetchResult {
        await usageCheck(of: credential).result
    }

    func usageCheck(of credential: PoolCredential) async -> (result: FetchResult, hasFreshQuota: Bool) {
        if credential.kind == .antigravity { return await antigravityUsageCheck(of: credential) }
        let url =
            credential.kind == .claude ? "https://api.anthropic.com/api/oauth/usage" : "https://chatgpt.com/backend-api/wham/usage"
        var headers = ["Authorization": "Bearer $TOKEN$", "User-Agent": "Relaybar/1.0"]
        if credential.kind == .claude { headers["anthropic-beta"] = "oauth-2025-04-20" }
        let body: [String: Any] = ["auth_index": credential.authIndex, "method": "GET", "url": url, "header": headers]
        guard let json = try? await call("POST", "requests/api-call", body: body), let status = json["status_code"] as? Int else {
            return (.failed, false)
        }
        let retry = ((json["header"] as? [String: Any])?["Retry-After"] as? [String])?.first
        let data = Data((json["body"] as? String ?? "").utf8)
        let result = UsageParser.response(
            status: status, body: data, retryAfter: retry,
            parse: credential.kind == .claude ? UsageParser.claude : UsageParser.codex)
        guard status == 200, let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (result, false)
        }
        let fresh =
            credential.kind == .claude
            ? UsageParser.claudeHasFreshQuota(parsed, minLeft: PoolOrder.lowPercent)
            : UsageParser.codexHasFreshQuota(parsed, minLeft: PoolOrder.lowPercent)
        return (result, fresh)
    }

    private func antigravityUsageCheck(of credential: PoolCredential) async -> (result: FetchResult, hasFreshQuota: Bool) {
        await AntigravityAPI.fetchQuotaCheck(token: "$TOKEN$", minLeft: PoolOrder.lowPercent) { url, headers, data in
            let body: [String: Any] = [
                "auth_index": credential.authIndex, "method": "POST", "url": url, "header": headers, "data": data,
            ]
            guard let json = try? await call("POST", "requests/api-call", body: body), let status = json["status_code"] as? Int else {
                return nil
            }
            let retry = ((json["header"] as? [String: Any])?["Retry-After"] as? [String])?.first
            return (status, retry, Data((json["body"] as? String ?? "").utf8))
        }
    }

    public func authLink(for kind: PoolKind, target: String? = nil) async throws -> PoolSignInLink {
        var query = ["provider": kind.rawValue]
        if let target, !target.isEmpty { query["name"] = target }
        let json = try await call("GET", "oauth/auth-url", query: query)
        guard let link = PoolSignInLink(kind: kind, answer: json) else { throw PoolError.badAnswer }
        return link
    }

    public func submitCallback(kind: PoolKind, code: String, state: String) async throws {
        _ = try await call("POST", "oauth/callback", body: ["provider": kind.rawValue, "code": code, "state": state], signed: false)
    }

    public func signInStatus(state: String) async throws -> OAuthStatus {
        let json = try await call("GET", "oauth/status", query: ["state": state])
        switch json["status"] as? String {
        case "wait": return .wait
        case "ok": return .ok
        case "error": return .error(json["error"] as? String ?? "Sign-in failed.")
        default: throw PoolError.badAnswer
        }
    }

    public func cancelSignIn(state: String) async {
        _ = try? await call("DELETE", "oauth/session", query: ["state": state])
    }
}
