import Foundation
import Testing

@testable import RelaybarCore

struct PoolUsageTests {
    private let soon = Date().addingTimeInterval(3600)
    private let later = Date().addingTimeInterval(7200)

    private func credential(_ email: String, _ kind: PoolKind = .claude, disabled: Bool = false, status: String = "active")
        -> PoolCredential
    {
        PoolCredential(name: email + ".json", authIndex: email, email: email, kind: kind, disabled: disabled, status: status)
    }

    private func active(_ used: Double, resets: Date? = nil, weekly: Double? = nil) -> FetchResult {
        .ok(session: Window(used: used, resetsAt: resets), weekly: weekly.map { Window(used: $0, resetsAt: later) })
    }

    @Test func cardsOfCombinedAccountsUseTheHelpersUsage() {
        let members = [
            PoolUsage.member(credential("work@example.com"), result: active(20, weekly: 7)),
            PoolUsage.member(credential("me@example.com", .codex), result: nil),
        ]
        let accounts = [
            PoolAccountInput(id: "wk", kind: .claude, name: "WK", email: "Work@Example.com"),
            PoolAccountInput(id: "cx", kind: .codex, name: "CX", email: "me@example.com"),
            PoolAccountInput(id: "me", kind: .claude, name: "ME", email: "me@example.com"),
        ]
        let usage = PoolUsage.cardUsage(accounts: accounts, members: members)
        #expect(usage["wk"] == .active(session: Window(used: 20, resetsAt: nil), weekly: Window(used: 7, resetsAt: later)))
        #expect(usage["cx"] == .unavailable)
        #expect(usage["me"] == nil)
    }

    @Test func averagesSignedInMembers() {
        let members = [
            PoolUsage.member(credential("a@example.com"), result: active(20, resets: later, weekly: 10)),
            PoolUsage.member(credential("b@example.com"), result: active(61, resets: soon, weekly: 30)),
            PoolUsage.member(credential("c@example.com", .codex), result: active(0)),
        ]
        let card = PoolUsage.card(kind: .claude, members: members)
        #expect(card.counted == 2)
        #expect(card.session?.left == 60)
        #expect(card.session?.resetsAt == soon)
        #expect(card.weekly?.left == 80)
        #expect(card.members.count == 2)
        #expect(PoolUsage.card(kind: .codex, members: members).session?.left == 100)
    }

    @Test func flagsSignedOutMembers() {
        let expired = PoolUsage.member(credential("a@example.com"), result: .expired)
        let stale = PoolUsage.member(credential("b@example.com", status: "error"), result: nil)
        let busy = PoolUsage.member(credential("c@example.com"), result: .failed)
        let fine = PoolUsage.member(credential("d@example.com"), result: active(50))
        #expect(expired.state == .signedOut)
        #expect(stale.state == .signedOut)
        #expect(busy.state == .unavailable)
        let card = PoolUsage.card(kind: .claude, members: [expired, stale, busy, fine])
        #expect(card.counted == 1)
        #expect(card.session?.left == 50)
        #expect(card.members.count == 4)
    }

    @Test func leavesOutPausedAccounts() {
        let paused = PoolUsage.member(credential("a@example.com", disabled: true), result: active(90))
        let fine = PoolUsage.member(credential("b@example.com"), result: active(10))
        #expect(paused.state == .paused)
        let card = PoolUsage.card(kind: .claude, members: [paused, fine])
        #expect(card.session?.left == 90)
        #expect(PoolUsage.card(kind: .claude, members: [paused]).session == nil)
        #expect(PoolUsage.card(kind: .claude, members: []).counted == 0)
    }

    @Test func fetchesEveryActiveAccountInOrder() async {
        let http = FakeHTTP()
        http.handler = { request in
            let sent = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [String: Any]
            let body = #"{"five_hour":{"utilization":\#(sent?["auth_index"] as? String == "a@example.com" ? 10 : 70)}}"#
            return ok(["status_code": 200, "body": body])
        }
        let management = PoolManagement(secret: "s", http: http.client)
        let list = [credential("a@example.com"), credential("p@example.com", disabled: true), credential("b@example.com")]
        let members = await PoolUsage.fetch(management: management, credentials: list)
        #expect(members.map(\.credential.email) == ["a@example.com", "p@example.com", "b@example.com"])
        #expect(
            members.map(\.state).map { state -> Int? in
                if case .active(let session, _, _) = state { return session?.left }
                return nil
            } == [90, nil, 30])
        #expect(http.requests.count == 2)
        #expect(!http.requests.contains { $0.url.host == "ipinfo.io" })
    }

    @Test func keepsPollingQuotaBlockedMembersAndFlagsExpiredOnes() async throws {
        let http = FakeHTTP()
        http.handler = { request in
            if request.url.path == "/v8/management/credentials" {
                return ok([
                    "files": [
                        [
                            "name": "claude-quota@example.com.json", "auth_index": "idx-claude-quota", "provider": "claude",
                            "email": "quota@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true, "recovery_stage": "quota_blocked",
                        ],
                        [
                            "name": "codex-quota@example.com.json", "auth_index": "idx-codex-quota", "provider": "codex",
                            "email": "quota@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true, "recovery_stage": "quota_blocked",
                        ],
                        [
                            "name": "claude-reauth@example.com.json", "auth_index": "idx-reauth", "provider": "claude",
                            "email": "reauth@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": true, "quota_blocked": false, "recovery_stage": "sign_in_required",
                        ],
                        [
                            "name": "claude-401@example.com.json", "auth_index": "idx-401", "provider": "claude",
                            "email": "expired@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": false, "recovery_stage": "loaded",
                        ],
                    ]
                ])
            }
            let sent = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [String: Any]
            switch sent?["auth_index"] as? String {
            case "idx-claude-quota":
                return ok(["status_code": 200, "body": #"{"seven_day":{"utilization":100.0,"resets_at":"2099-01-02T00:00:00Z"}}"#])
            case "idx-codex-quota":
                return ok([
                    "status_code": 200,
                    "body": #"{"rate_limit":{"primary_window":{"used_percent":11,"reset_at":4070908800,"limit_window_seconds":604800}}}"#,
                ])
            case "idx-401":
                return ok(["status_code": 401, "body": "{}"])
            default:
                return ok(["status_code": 500, "body": "{}"])
            }
        }
        let management = PoolManagement(secret: "s", http: http.client)
        let credentials = try await management.credentials()
        let members = await PoolUsage.fetch(management: management, credentials: credentials)
        #expect(members.count == 4)
        if case .active(_, let weekly, _) = members[0].state {
            #expect(weekly?.left == 0)
        } else {
            Issue.record("expected quota-blocked Claude member to stay active, got \(members[0].state)")
        }
        if case .active(_, let weekly, _) = members[1].state {
            #expect(weekly?.left == 89)
        } else {
            Issue.record("expected quota-blocked Codex member to stay active, got \(members[1].state)")
        }
        #expect(members[2].state == .signedOut)
        #expect(members[3].state == .signedOut)
        let polled = http.requests.filter { $0.url.path == "/v8/management/requests/api-call" }
        #expect(polled.count == 3)
    }

    @Test func clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom() async throws {
        let http = FakeHTTP()
        http.handler = { request in
            if request.url.path == "/v8/management/credentials" {
                return ok([
                    "files": [
                        [
                            "name": "codex-a@example.com.json", "auth_index": "idx-stale-codex", "provider": "codex",
                            "email": "a@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true, "recovery_stage": "quota_blocked",
                            "cooldowns": [
                                [
                                    "scope": "credential", "reason": "credential_quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 215000,
                                ],
                                [
                                    "scope": "model", "model_key": "gpt-6-luna", "reason": "quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 215000,
                                ],
                            ],
                        ],
                        [
                            "name": "codex-b@example.com.json", "auth_index": "idx-healthy-codex", "provider": "codex",
                            "email": "b@example.com", "disabled": false, "status": "active", "unavailable": false,
                            "requires_sign_in": false, "quota_blocked": false, "cooldowns": [],
                        ],
                    ]
                ])
            }
            if request.url.path == "/v8/management/routing/cooldown/reset" {
                return ok(["status": "ok", "auth_index": "idx-stale-codex", "models": ["gpt-6-luna"]])
            }
            let sent = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [String: Any]
            switch sent?["auth_index"] as? String {
            case "idx-stale-codex":
                return ok([
                    "status_code": 200,
                    "body": #"{"rate_limit":{"primary_window":{"used_percent":17,"reset_at":4070908800,"limit_window_seconds":604800}}}"#,
                ])
            case "idx-healthy-codex":
                return ok([
                    "status_code": 200,
                    "body": #"{"rate_limit":{"primary_window":{"used_percent":40,"reset_at":4070908800,"limit_window_seconds":604800}}}"#,
                ])
            default:
                return ok(["status_code": 500, "body": "{}"])
            }
        }
        let management = PoolManagement(secret: "s", http: http.client)
        let credentials = try await management.credentials()
        let members = await PoolUsage.fetch(management: management, credentials: credentials)
        let resets = http.requests.filter { $0.url.path == "/v8/management/routing/cooldown/reset" }
        #expect(resets.count == 1)
        let resetRequest = try #require(resets.first)
        #expect(resetRequest.method == "POST")
        let resetBody = try #require(try JSONSerialization.jsonObject(with: resetRequest.body ?? Data()) as? [String: Any])
        #expect(resetBody["auth_index"] as? String == "idx-stale-codex")
        #expect(!members[0].credential.quotaBlocked)
        let plan = PoolOrder.plan(kind: .codex, members: members, saved: ["a@example.com", "b@example.com"], mode: .manual)
        #expect(plan.effective.map(\.credential.email) == ["a@example.com", "b@example.com"])
        #expect(plan.inUse?.credential.email == "a@example.com")
    }

    @Test func keepsGenuineModelOrFailedCooldownsBlocked() async throws {
        let http = FakeHTTP()
        http.handler = { request in
            if request.url.path == "/v8/management/credentials" {
                return ok([
                    "files": [
                        [
                            "name": "claude-exhausted.json", "auth_index": "idx-exhausted", "provider": "claude",
                            "email": "exhausted@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 9000]],
                        ],
                        [
                            "name": "claude-low.json", "auth_index": "idx-low", "provider": "claude",
                            "email": "low@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 9000]],
                        ],
                        [
                            "name": "claude-low-session.json", "auth_index": "idx-low-session", "provider": "claude",
                            "email": "lowsession@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 9000]],
                        ],
                        [
                            "name": "claude-model-only.json", "auth_index": "idx-model-only", "provider": "claude",
                            "email": "model@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "model", "model_key": "claude-opus", "reason": "quota", "remaining_seconds": 900]],
                        ],
                        [
                            "name": "claude-challenge.json", "auth_index": "idx-challenge", "provider": "claude",
                            "email": "challenge@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "cloudflare_challenge", "remaining_seconds": 300]],
                        ],
                        [
                            "name": "ag-extra-empty.json", "auth_index": "idx-ag-extra", "provider": "antigravity",
                            "email": "ag@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "quota", "remaining_seconds": 3600]],
                        ],
                        [
                            "name": "codex-empty-windows.json", "auth_index": "idx-empty-win", "provider": "codex",
                            "email": "empty@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 3600]],
                        ],
                        [
                            "name": "codex-failed-usage.json", "auth_index": "idx-failed-usage", "provider": "codex",
                            "email": "failed@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 3600]],
                        ],
                        [
                            "name": "codex-spark-empty.json", "auth_index": "idx-spark-empty", "provider": "codex",
                            "email": "spark@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 3600]],
                        ],
                        [
                            "name": "codex-disallowed.json", "auth_index": "idx-disallowed", "provider": "codex",
                            "email": "disallowed@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 3600]],
                        ],
                        [
                            "name": "claude-opus-empty.json", "auth_index": "idx-opus-empty", "provider": "claude",
                            "email": "opus@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 3600]],
                        ],
                        [
                            "name": "codex-mixed-cooldown.json", "auth_index": "idx-mixed-cooldown", "provider": "codex",
                            "email": "mixed@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [
                                [
                                    "scope": "credential", "reason": "credential_quota",
                                    "retry_at": "2099-01-05T05:01:18Z", "remaining_seconds": 3600,
                                ],
                                [
                                    "scope": "model", "model_key": "gpt-6-luna", "reason": "quota",
                                    "retry_at": "2099-01-06T05:01:18Z", "remaining_seconds": 90000,
                                ],
                            ],
                        ],
                        [
                            "name": "codex-reset-fails.json", "auth_index": "idx-reset-fails", "provider": "codex",
                            "email": "resetfails@example.com", "disabled": false, "status": "error", "unavailable": true,
                            "requires_sign_in": false, "quota_blocked": true,
                            "cooldowns": [["scope": "credential", "reason": "credential_quota", "remaining_seconds": 3600]],
                        ],
                    ]
                ])
            }
            if request.url.path == "/v8/management/routing/cooldown/reset" {
                return HTTPResponse(status: 404, body: Data())
            }
            let sent = (try? JSONSerialization.jsonObject(with: request.body ?? Data())) as? [String: Any]
            let url = sent?["url"] as? String ?? ""
            switch sent?["auth_index"] as? String {
            case "idx-exhausted":
                return ok(["status_code": 200, "body": #"{"seven_day":{"utilization":100.0,"resets_at":"2099-01-02T00:00:00Z"}}"#])
            case "idx-low":
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"five_hour":{"utilization":20.0,"resets_at":"2099-01-01T05:00:00Z"},"seven_day":{"utilization":91.0,"resets_at":"2099-01-02T00:00:00Z"}}"#,
                ])
            case "idx-low-session":
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"five_hour":{"utilization":91.0,"resets_at":"2099-01-01T05:00:00Z"},"seven_day":{"utilization":10.0,"resets_at":"2099-01-02T00:00:00Z"}}"#,
                ])
            case "idx-model-only", "idx-challenge":
                return ok(["status_code": 200, "body": #"{"seven_day":{"utilization":10.0,"resets_at":"2099-01-02T00:00:00Z"}}"#])
            case "idx-ag-extra":
                if url.contains("loadCodeAssist") { return ok(["status_code": 200, "body": "{}"]) }
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"groups":[{"displayName":"Gemini Models","buckets":[{"bucketId":"gemini-5h","window":"5h","remainingFraction":0.9},{"bucketId":"gemini-weekly","window":"weekly","remainingFraction":0.8}]},{"displayName":"Claude and GPT models","buckets":[{"bucketId":"3p-5h","window":"5h","remainingFraction":0.9},{"bucketId":"3p-weekly","window":"weekly","remainingFraction":0.0,"resetTime":"2099-01-05T00:00:00Z"}]}]}"#,
                ])
            case "idx-empty-win":
                return ok(["status_code": 200, "body": #"{"rate_limit":{}}"#])
            case "idx-failed-usage":
                return ok(["status_code": 500, "body": "{}"])
            case "idx-spark-empty":
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":17,"reset_at":4070908800,"limit_window_seconds":604800}},"additional_rate_limits":[{"limit_name":"GPT-5.3-Codex-Spark","rate_limit":{"allowed":false,"limit_reached":true,"primary_window":{"used_percent":100,"reset_at":4070908800,"limit_window_seconds":18000}}}]}"#,
                ])
            case "idx-disallowed":
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"rate_limit":{"allowed":false,"limit_reached":true,"primary_window":{"used_percent":17,"reset_at":4070908800,"limit_window_seconds":604800}}}"#,
                ])
            case "idx-opus-empty":
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"five_hour":{"utilization":10.0,"resets_at":"2099-01-01T05:00:00Z"},"seven_day":{"utilization":20.0,"resets_at":"2099-01-02T00:00:00Z"},"seven_day_opus":{"utilization":100.0,"resets_at":"2099-01-02T00:00:00Z"}}"#,
                ])
            case "idx-mixed-cooldown":
                return ok([
                    "status_code": 200,
                    "body":
                        #"{"rate_limit":{"allowed":true,"limit_reached":false,"primary_window":{"used_percent":10,"reset_at":4070908800,"limit_window_seconds":604800}}}"#,
                ])
            case "idx-reset-fails":
                return ok([
                    "status_code": 200,
                    "body": #"{"rate_limit":{"primary_window":{"used_percent":10,"reset_at":4070908800,"limit_window_seconds":604800}}}"#,
                ])
            default:
                return ok(["status_code": 500, "body": "{}"])
            }
        }
        let management = PoolManagement(secret: "s", http: http.client)
        let credentials = try await management.credentials()
        let members = await PoolUsage.fetch(management: management, credentials: credentials)
        let resets = http.requests.filter { $0.url.path == "/v8/management/routing/cooldown/reset" }
        #expect(resets.count == 1)
        let attempted = try #require(resets.first.flatMap { try? JSONSerialization.jsonObject(with: $0.body ?? Data()) as? [String: Any] })
        #expect(attempted["auth_index"] as? String == "idx-reset-fails")
        #expect(members.allSatisfy { $0.credential.quotaBlocked })
    }
}
