import Foundation
import Testing

@testable import RelaybarCore

struct PoolAPITests {
    private func api(_ http: FakeHTTP) -> PoolManagement { PoolManagement(secret: "msecret", http: http.client) }

    @Test func listsCredentialsFromTheRealShape() async throws {
        let http = FakeHTTP()
        http.handler = { _ in ok(sampleCredentials) }
        let list = try await api(http).credentials()
        #expect(list.count == 2)
        #expect(
            list[0]
                == PoolCredential(
                    name: "claude-ann@example.com.json", authIndex: "idx-ann", email: "ann@example.com", kind: .claude,
                    disabled: false,
                    status: "active", modified: "2026-10-29T07:20:14.948138439Z"))
        #expect(list[1].kind == .codex)
        #expect(list[1].disabled)
        #expect(list.map(\.priority) == [0, 7])
        let request = try #require(http.requests.first)
        #expect(request.url.absoluteString == "http://127.0.0.1:8317/v8/management/credentials")
        #expect(request.headers["Authorization"] == "Bearer msecret")
    }

    @Test func skipsLoginsOfOtherProviders() async throws {
        let http = FakeHTTP()
        http.handler = { _ in ok(["files": [["name": "x.json", "auth_index": "1", "provider": "kimi"], ["name": "y"]]]) }
        #expect(try await api(http).credentials().isEmpty)
    }

    @Test func decodesSignInAndQuotaFlagsFromCredentials() async throws {
        let http = FakeHTTP()
        http.handler = { _ in
            ok([
                "files": [
                    [
                        "name": "claude-quota.json", "auth_index": "1", "provider": "claude", "email": "a@example.com",
                        "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                    ],
                    [
                        "name": "claude-reauth.json", "auth_index": "2", "provider": "claude", "email": "b@example.com",
                        "disabled": false, "status": "active", "requires_sign_in": true, "quota_blocked": false,
                    ],
                    [
                        "name": "codex-expired.json", "auth_index": "3", "provider": "codex", "email": "c@example.com",
                        "disabled": false, "status": "expired", "requires_sign_in": false, "quota_blocked": false,
                    ],
                    [
                        "name": "claude-legacy-error.json", "auth_index": "4", "provider": "claude", "email": "d@example.com",
                        "disabled": false, "status": "error",
                    ],
                ]
            ])
        }
        let list = try await api(http).credentials()
        #expect(list.count == 4)
        #expect(list[0].requiresSignIn == false)
        #expect(list[0].quotaBlocked)
        #expect(!list[0].needsSignIn)
        #expect(list[1].requiresSignIn == true)
        #expect(!list[1].quotaBlocked)
        #expect(list[1].needsSignIn)
        #expect(list[2].needsSignIn)
        #expect(list[3].requiresSignIn == nil)
        #expect(!list[3].quotaBlocked)
        #expect(list[3].needsSignIn)
    }

    @Test func decodesCredentialQuotaCooldownAndResetsCooldown() async throws {
        let http = FakeHTTP()
        http.handler = { request in
            if request.url.path == "/v8/management/credentials" {
                return ok([
                    "files": [
                        [
                            "name": "codex-cred-quota.json", "auth_index": "idx-1", "provider": "codex", "email": "a@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [
                                [
                                    "scope": "credential", "reason": "credential_quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 1200,
                                ],
                                [
                                    "scope": "model", "model_key": "gpt-6-luna", "reason": "quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 1200,
                                ],
                            ],
                        ],
                        [
                            "name": "ag-quota.json", "auth_index": "idx-2", "provider": "antigravity", "email": "b@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "quota", "remaining_seconds": 600]],
                        ],
                        [
                            "name": "codex-mixed-time.json", "auth_index": "idx-3", "provider": "codex", "email": "c@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [
                                [
                                    "scope": "credential", "reason": "credential_quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 1200,
                                ],
                                [
                                    "scope": "model", "model_key": "gpt-spark", "reason": "quota",
                                    "retry_at": "2099-01-06T05:01:18Z", "remaining_seconds": 87600,
                                ],
                            ],
                        ],
                        [
                            "name": "claude-mixed-reason.json", "auth_index": "idx-4", "provider": "claude", "email": "d@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [
                                [
                                    "scope": "credential", "reason": "credential_quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 1200,
                                ],
                                [
                                    "scope": "model", "model_key": "claude-old", "reason": "not_found",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 1200,
                                ],
                            ],
                        ],
                        [
                            "name": "claude-model.json", "auth_index": "idx-5", "provider": "claude", "email": "e@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "model", "model_key": "claude-opus", "reason": "quota", "remaining_seconds": 600]],
                        ],
                        [
                            "name": "claude-cf.json", "auth_index": "idx-6", "provider": "claude", "email": "f@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "cloudflare_challenge", "remaining_seconds": 120]],
                        ],
                        [
                            "name": "codex-legacy.json", "auth_index": "idx-7", "provider": "codex", "email": "g@example.com",
                            "disabled": false, "status": "error", "requires_sign_in": false, "quota_blocked": true,
                        ],
                    ]
                ])
            }
            return ok(["status": "ok", "auth_index": "idx-1", "models": []])
        }
        let management = api(http)
        let list = try await management.credentials()
        #expect(list.map(\.credentialQuotaCooldown) == [true, true, false, false, false, false, false])

        try await management.resetCooldown(authIndex: "idx-1")
        let reset = try #require(http.requests.last)
        #expect(reset.method == "POST")
        #expect(reset.url.path == "/v8/management/routing/cooldown/reset")
        #expect(reset.headers["Authorization"] == "Bearer msecret")
        let body = try #require(try JSONSerialization.jsonObject(with: reset.body ?? Data()) as? [String: Any])
        #expect(body["auth_index"] as? String == "idx-1")

        http.handler = { _ in HTTPResponse(status: 404, body: Data()) }
        await #expect(throws: PoolError.rejected(404)) { try await management.resetCooldown(authIndex: "idx-1") }
    }

    @Test func pausesResumesAndSignsOut() async throws {
        let http = FakeHTTP()
        http.handler = { _ in ok(["status": "ok"]) }
        let management = api(http)
        try await management.setPaused(name: "claude-ann@example.com.json", paused: true)
        try await management.setPaused(name: "claude-ann@example.com.json", paused: false)
        try await management.signOut(name: "claude-ann@example.com.json")
        let requests = http.requests
        #expect(requests[0].method == "PATCH")
        #expect(requests[0].url.path == "/v8/management/credentials/status")
        let first = try #require(try JSONSerialization.jsonObject(with: requests[0].body ?? Data()) as? [String: Any])
        #expect(first["name"] as? String == "claude-ann@example.com.json")
        #expect(first["disabled"] as? Bool == true)
        let second = try #require(try JSONSerialization.jsonObject(with: requests[1].body ?? Data()) as? [String: Any])
        #expect(second["disabled"] as? Bool == false)
        #expect(requests[2].method == "DELETE")
        #expect(requests[2].url.query == "name=claude-ann@example.com.json")
    }

    @Test func readsUsageThroughTheRequestCall() async throws {
        let http = FakeHTTP()
        let body =
            #"{"five_hour":{"utilization":25,"resets_at":"2099-01-01T00:00:00Z"},"seven_day":{"utilization":40,"resets_at":"2099-01-02T00:00:00Z"}}"#
        http.handler = { _ in ok(["status_code": 200, "header": ["Content-Type": ["application/json"]], "body": body]) }
        let credential = PoolCredential(
            name: "n", authIndex: "idx", email: "a@example.com", kind: .claude, disabled: false, status: "active")
        let result = await api(http).usage(of: credential)
        guard case .ok(let session, let weekly, _) = result else {
            Issue.record("not ok: \(result)")
            return
        }
        #expect(session?.left == 75)
        #expect(weekly?.left == 60)
        let sent = try #require(try JSONSerialization.jsonObject(with: http.requests[0].body ?? Data()) as? [String: Any])
        #expect(sent["auth_index"] as? String == "idx")
        #expect(sent["url"] as? String == "https://api.anthropic.com/api/oauth/usage")
        let headers = try #require(sent["header"] as? [String: String])
        #expect(headers["Authorization"] == "Bearer $TOKEN$")
        #expect(headers["anthropic-beta"] == "oauth-2025-04-20")
    }

    @Test func readsCodexUsageAndErrors() async {
        let http = FakeHTTP()
        let codex = PoolCredential(name: "n", authIndex: "idx", email: "a@example.com", kind: .codex, disabled: false, status: "active")
        let body = #"{"rate_limit":{"primary_window":{"used_percent":10,"reset_at":4070908800,"limit_window_seconds":18000}}}"#
        http.handler = { _ in ok(["status_code": 200, "body": body]) }
        let result = await api(http).usage(of: codex)
        if case .ok(let session, _, _) = result { #expect(session?.left == 90) } else { Issue.record("not ok") }
        #expect(http.requests[0].url.path == "/v8/management/requests/api-call")
        let sent = (try? JSONSerialization.jsonObject(with: http.requests[0].body ?? Data())) as? [String: Any]
        #expect(sent?["url"] as? String == "https://chatgpt.com/backend-api/wham/usage")
        http.handler = { _ in ok(["status_code": 401, "body": "{}"]) }
        #expect(await api(http).usage(of: codex) == .expired)
        http.handler = { _ in ok(["status_code": 429, "header": ["Retry-After": ["30"]], "body": "{}"]) }
        #expect(await api(http).usage(of: codex) == .rateLimited(retryAfter: 30))
        http.handler = { _ in nil }
        #expect(await api(http).usage(of: codex) == .failed)
    }

    @Test func readsAntigravityUsageAndCredentialsThroughTheHelper() async throws {
        let http = FakeHTTP()
        let ag = PoolCredential(
            name: "antigravity-sam@example.com.json", authIndex: "idx-ag", email: "sam@example.com", kind: .antigravity, disabled: false,
            status: "active")
        http.handler = { request in
            if request.url.path == "/v8/management/credentials" {
                return ok([
                    "files": [
                        [
                            "name": ag.name, "auth_index": ag.authIndex, "provider": "antigravity", "email": ag.email, "disabled": false,
                            "status": "active",
                        ]
                    ]
                ])
            }
            let sent = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [String: Any]
            let url = sent?["url"] as? String ?? ""
            if url.contains("loadCodeAssist") {
                return ok(["status_code": 200, "body": #"{"cloudaicompanionProject":"proj-ag"}"#])
            }
            if url.contains("daily-cloudcode-pa") {
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"groups":[{"displayName":"Gemini Models","buckets":[{"bucketId":"gemini-5h","window":"5h","remainingFraction":0.6}]}]}"#,
                ])
            }
            return ok([
                "status_code": 200,
                "body":
                    #"{"groups":[{"displayName":"Gemini Models","buckets":[{"bucketId":"gemini-weekly","window":"weekly","remainingFraction":0.8}]},{"displayName":"Claude and GPT models","buckets":[{"bucketId":"3p-5h","window":"5h","remainingFraction":0.9},{"bucketId":"3p-weekly","window":"weekly","remainingFraction":0.95}]}]}"#,
            ])
        }
        let listed = try await api(http).credentials()
        #expect(listed.map(\.kind) == [.antigravity])
        let result = await api(http).usage(of: ag)
        guard case .ok(let session, let weekly, let extras) = result else {
            Issue.record("not ok: \(result)")
            return
        }
        #expect(session?.left == 60 && weekly?.left == 80)
        #expect(extras.map(\.label) == ["3p 5h", "3p 7d"])
        let calls = http.requests.filter { $0.url.path == "/v8/management/requests/api-call" }
        #expect(calls.count == 3)
        let summaryReq = try #require(try JSONSerialization.jsonObject(with: calls[1].body ?? Data()) as? [String: Any])
        #expect(summaryReq["method"] as? String == "POST")
        #expect((summaryReq["data"] as? String)?.contains("proj-ag") == true)

        http.handler = { _ in ok(["status_code": 401, "body": "{}"]) }
        #expect(await api(http).usage(of: ag) == .expired)
        http.handler = { request in
            let sent = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [String: Any]
            if (sent?["url"] as? String)?.contains("loadCodeAssist") == true { return ok(["status_code": 200, "body": "{}"]) }
            return ok(["status_code": 429, "header": ["Retry-After": ["45"]], "body": "{}"])
        }
        #expect(await api(http).usage(of: ag) == .rateLimited(retryAfter: 45))
        http.handler = { _ in nil }
        #expect(await api(http).usage(of: ag) == .failed)
    }

    @Test func checksTheHelperIsUp() async {
        let http = FakeHTTP()
        http.handler = { $0.headers["Authorization"] == nil ? HTTPResponse(status: 401) : HTTPResponse(status: 200) }
        let management = api(http)
        #expect(await management.isUp())
        #expect(await management.modelsAnswer(accessKey: "k"))
        http.handler = { _ in nil }
        #expect(await !management.isUp())
        #expect(await !management.modelsAnswer(accessKey: "k"))
    }

    @Test func explainsFailures() async {
        let http = FakeHTTP()
        http.handler = { _ in nil }
        await #expect(throws: PoolError.unreachable) { try await api(http).credentials() }
        http.handler = { _ in HTTPResponse(status: 401, body: Data()) }
        await #expect(throws: PoolError.rejected(401)) { try await api(http).signOut(name: "x") }
        http.handler = { _ in HTTPResponse(status: 200, body: Data("nope".utf8)) }
        await #expect(throws: PoolError.badAnswer) { try await api(http).credentials() }
        http.handler = { _ in ok(["files": "no"]) }
        await #expect(throws: PoolError.badAnswer) { try await api(http).credentials() }
        for error in [PoolError.unreachable, .rejected(500), .badAnswer] { #expect(error.errorDescription?.isEmpty == false) }
    }

    @Test func signInStatusAnswers() async throws {
        let http = FakeHTTP()
        let management = api(http)
        http.handler = { _ in ok(["status": "wait"]) }
        #expect(try await management.signInStatus(state: "s") == .wait)
        http.handler = { _ in ok(["status": "ok"]) }
        #expect(try await management.signInStatus(state: "s") == .ok)
        http.handler = { _ in HTTPResponse(status: 400, body: json(["status": "error", "error": "unknown or expired state"])) }
        #expect(try await management.signInStatus(state: "s") == .error("unknown or expired state"))
        http.handler = { _ in ok(["status": "weird"]) }
        await #expect(throws: PoolError.badAnswer) { try await management.signInStatus(state: "s") }
        await management.cancelSignIn(state: "s")
        #expect(http.requests.last?.method == "DELETE")
        #expect(http.requests.last?.url.path == "/v8/management/oauth/session")
    }

    @Test func callbackPostCarriesNoManagementKey() async throws {
        let http = FakeHTTP()
        http.handler = { _ in ok(["status": "ok"]) }
        try await api(http).submitCallback(kind: .codex, code: "c", state: "s")
        let request = try #require(http.requests.first)
        #expect(request.headers["Authorization"] == nil)
        let sent = try #require(try JSONSerialization.jsonObject(with: request.body ?? Data()) as? [String: String])
        #expect(sent == ["provider": "codex", "code": "c", "state": "s"])
    }

    @Test func requestsTargetedAuthLinkWhenTargetIsGiven() async throws {
        let http = FakeHTTP()
        let authURL =
            "https://auth.openai.com/oauth/authorize?client_id=app&redirect_uri=http%3A%2F%2Flocalhost%3A1455%2Fauth%2Fcallback&response_type=code&state=st456"
        http.handler = { _ in ok(["status": "ok", "state": "st456", "url": authURL]) }
        let management = api(http)
        _ = try await management.authLink(for: .codex, target: "codex-cat+work@example.com.json")
        _ = try await management.authLink(for: .codex, target: "")
        _ = try await management.authLink(for: .codex)
        #expect(http.requests.count == 3)
        #expect(http.requests[0].url.query?.contains("cat%2Bwork") == true)
        let first = try #require(URLComponents(url: http.requests[0].url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(first.first { $0.name == "provider" }?.value == "codex")
        #expect(first.first { $0.name == "name" }?.value == "codex-cat+work@example.com.json")
        let second = try #require(URLComponents(url: http.requests[1].url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(second.contains { $0.name == "name" } == false)
        let third = try #require(URLComponents(url: http.requests[2].url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(third.contains { $0.name == "name" } == false)
    }
}
