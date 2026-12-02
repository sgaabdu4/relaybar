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
}
