import Foundation
import Testing

@testable import RelaybarCore

struct PoolAccountsTests {
    private func credential(_ email: String, _ kind: PoolKind, disabled: Bool = false, status: String = "active") -> PoolCredential {
        PoolCredential(
            name: "\(kind.rawValue)-\(email).json", authIndex: email, email: email, kind: kind, disabled: disabled, status: status)
    }

    private func member(_ email: String, _ kind: PoolKind, disabled: Bool = false, status: String = "active") -> PoolMember {
        PoolUsage.member(credential(email, kind, disabled: disabled, status: status), result: .ok(session: nil, weekly: nil))
    }

    private let ann = PoolAccountInput(id: "/h/.claude-ann", kind: .claude, name: "Ann", email: "Ann@Example.com")
    private let bob = PoolAccountInput(id: "/h/.claude-bob", kind: .claude, name: "Bob", email: "bob@example.com")
    private let cat = PoolAccountInput(id: "/h/.codex-cat", kind: .codex, name: "Cat", email: "cat@example.com")

    @Test func matchesLoginsByEmail() {
        let rows = PoolAccounts.rows(
            accounts: [ann, bob, cat], members: [member("ann@example.com", .claude), member("cat@example.com", .claude)])
        #expect(rows[0].state == .active)
        #expect(rows[0].credential?.name == "claude-ann@example.com.json")
        #expect(rows[1].state == .notInHelper)
        #expect(rows[2].state == .notInHelper)
        let noEmail = PoolAccountInput(id: "x", kind: .claude, name: "X", email: nil)
        let noEmailRow = PoolAccounts.rows(accounts: [noEmail], members: [member("a@example.com", .claude)])[0]
        #expect(noEmailRow.state == .notInHelper)
        if case .blocked = PoolAccounts.toggle(noEmailRow) {} else { Issue.record("expected blocked without email") }
    }

    @Test func onlyAccountsInTheHelperAndOnCountAsCombined() {
        let dan = PoolAccountInput(id: "/h/.claude-dan", kind: .claude, name: "Dan", email: "dan@example.com")
        let eve = PoolAccountInput(id: "/h/.codex-eve", kind: .codex, name: "Eve", email: "eve@example.com")
        let combined = PoolAccounts.combined(
            accounts: [ann, bob, cat, dan, eve],
            members: [
                member("ann@example.com", .claude), member("bob@example.com", .claude, disabled: true),
                PoolMember(credential: credential("dan@example.com", .claude), state: .signedOut), member("eve@example.com", .codex),
            ])
        #expect(combined.map(\.name) == ["Ann", "Eve"])
    }

    @Test func pausesAndResumes() async throws {
        let dan = PoolAccountInput(id: "/h/.claude-dan", kind: .claude, name: "Dan", email: "dan@example.com")
        let rows = PoolAccounts.rows(
            accounts: [ann, bob, dan],
            members: [
                member("ann@example.com", .claude), member("bob@example.com", .claude, disabled: true), member("dan@example.com", .claude),
            ])
        #expect(rows[1].state == .paused)
        let pause = PoolAccounts.toggle(rows[0])
        #expect(pause == .pause("claude-ann@example.com.json"))
        #expect(PoolAccounts.toggle(rows[1]) == .resume("claude-bob@example.com.json"))
        let http = FakeHTTP()
        http.handler = { _ in ok(["status": "ok"]) }
        let management = PoolManagement(secret: "s", http: http.client)
        try await PoolAccounts.apply(pause, management: management)
        try await PoolAccounts.apply(.resume("claude-bob@example.com.json"), management: management)
        try await PoolAccounts.apply(.signIn(.claude), management: management)
        #expect(http.requests.count == 2)
        let bodies = http.requests.compactMap { try? JSONSerialization.jsonObject(with: $0.body ?? Data()) as? [String: Any] }
        #expect(bodies.map { $0["disabled"] as? Bool } == [true, false])
    }

    @Test func blocksASecondPauseBeforeTheFirstOneFinishes() {
        let accounts = [ann, bob]
        let before = [member("ann@example.com", .claude), member("bob@example.com", .claude)]
        let first = PoolAccounts.toggle(PoolAccounts.rows(accounts: accounts, members: before)[0])
        #expect(first == .pause("claude-ann@example.com.json"))
        let after = PoolAccounts.assuming(first, in: before)
        let rows = PoolAccounts.rows(accounts: accounts, members: after)
        #expect(rows[0].state == .paused)
        guard case .blocked = PoolAccounts.toggle(rows[1]) else {
            Issue.record("a second pause was allowed while the first was still running")
            return
        }
        #expect(PoolAccounts.assuming(.resume("claude-ann@example.com.json"), in: before) == before)
    }

    @Test func checksTheLiveListBeforePausing() {
        let ann = credential("ann@example.com", .claude)
        let live = { (other: PoolCredential) in [ann, other, self.credential("cat@example.com", .codex)] }
        #expect(PoolAccounts.canPause(ann.name, in: live(credential("bob@example.com", .claude))))
        #expect(!PoolAccounts.canPause(ann.name, in: live(credential("bob@example.com", .claude, disabled: true))))
        #expect(!PoolAccounts.canPause(ann.name, in: live(credential("bob@example.com", .claude, status: "expired"))))
        #expect(!PoolAccounts.canPause(ann.name, in: [ann, credential("cat@example.com", .codex)]))
        #expect(!PoolAccounts.canPause("claude-gone@example.com.json", in: [ann]))
    }

    @Test func signsInAMissingAccount() {
        let rows = PoolAccounts.rows(accounts: [ann, bob], members: [member("ann@example.com", .claude, status: "error")])
        #expect(rows[0].state == .signedOut)
        #expect(PoolAccounts.toggle(rows[0]) == .signIn(.claude, target: "claude-ann@example.com.json"))
        #expect(PoolAccounts.toggle(rows[1]) == .signIn(.claude))
    }

    @Test func listsAndStartsTargetedReSignInForPooledAccounts() {
        let dan = PoolAccountInput(id: "/h/.claude-dan", kind: .claude, name: "Dan", email: "dan@example.com")
        let rows = PoolAccounts.reSignInRows(
            accounts: [ann, bob, cat, dan],
            members: [
                member("ann@example.com", .claude),
                member("bob@example.com", .claude, disabled: true),
                member("dan@example.com", .claude, status: "error"),
            ])
        #expect(rows.map(\.account.name) == ["Ann", "Bob", "Dan"])
        #expect(rows.map(\.state) == [.active, .paused, .signedOut])
        #expect(PoolAccounts.reSignIn(rows[0]) == .signIn(.claude, target: "claude-ann@example.com.json"))
        #expect(PoolAccounts.reSignIn(rows[1]) == .signIn(.claude, target: "claude-bob@example.com.json"))
        #expect(PoolAccounts.reSignIn(rows[2]) == .signIn(.claude, target: "claude-dan@example.com.json"))
        let noEmail = PoolAccountRow(
            account: PoolAccountInput(id: "x", kind: .claude, name: "X", email: nil), state: .active,
            credential: credential("x@example.com", .claude), canPause: false)
        if case .blocked = PoolAccounts.reSignIn(noEmail) {} else { Issue.record("expected blocked without email") }
    }

    @Test func keepsTheLastAccountOfEachKind() {
        let rows = PoolAccounts.rows(
            accounts: [ann, bob, cat],
            members: [
                member("ann@example.com", .claude), member("bob@example.com", .claude, disabled: true), member("cat@example.com", .codex),
            ])
        #expect(!rows[0].canPause)
        #expect(!rows[2].canPause)
        guard case .blocked(let why) = PoolAccounts.toggle(rows[0]) else {
            Issue.record("pausing the last Claude account was allowed")
            return
        }
        #expect(why.contains("Claude"))
        guard case .blocked = PoolAccounts.toggle(rows[2]) else {
            Issue.record("pausing the last Codex account was allowed")
            return
        }
        let two = PoolAccounts.rows(
            accounts: [ann, bob], members: [member("ann@example.com", .claude), member("bob@example.com", .claude)])
        #expect(two.allSatisfy({ $0.canPause }))
        let withSignedOut = PoolAccounts.rows(
            accounts: [ann, bob], members: [member("ann@example.com", .claude), member("bob@example.com", .claude, status: "error")])
        #expect(!withSignedOut[0].canPause)
    }

    @Test func treatsQuotaBlockedAccountsAsActiveAndPausable() {
        let healthy = PoolCredential(
            name: "claude-ann@example.com.json", authIndex: "ann", email: "ann@example.com", kind: .claude, disabled: false,
            status: "active", requiresSignIn: false, quotaBlocked: false)
        let quotaBlocked = PoolCredential(
            name: "claude-bob@example.com.json", authIndex: "bob", email: "bob@example.com", kind: .claude, disabled: false,
            status: "error", requiresSignIn: false, quotaBlocked: true)
        let members = [
            PoolUsage.member(healthy, result: .ok(session: nil, weekly: Window(used: 58, resetsAt: nil))),
            PoolUsage.member(quotaBlocked, result: .ok(session: nil, weekly: Window(used: 100, resetsAt: nil))),
        ]
        let rows = PoolAccounts.rows(accounts: [ann, bob], members: members)
        #expect(rows.map(\.state) == [.active, .active])
        #expect(rows.allSatisfy({ $0.canPause }))
        #expect(PoolAccounts.canPause(healthy.name, in: [healthy, quotaBlocked]))
        let reauth = PoolCredential(
            name: "claude-bob@example.com.json", authIndex: "bob", email: "bob@example.com", kind: .claude, disabled: false,
            status: "error", requiresSignIn: true, quotaBlocked: false)
        #expect(!PoolAccounts.canPause(healthy.name, in: [healthy, reauth]))
    }

    @Test func everyAddedAccountMissingFromTheHelperGetsASignIn() {
        let dan = PoolAccountInput(id: "/h/.claude-dan", kind: .claude, name: "Dan", email: "dan@example.com")
        let members = [
            member("ann@example.com", .claude), PoolMember(credential: credential("dan@example.com", .claude), state: .signedOut),
        ]
        let rows = PoolAccounts.addedNeedingSignIn([bob.id, dan.id, ann.id], accounts: [ann, bob, cat, dan], members: members)
        #expect(rows.map(\.account.name) == ["Bob", "Dan"])
        #expect(rows.map { PoolAccounts.toggle($0) } == [.signIn(.claude), .signIn(.claude, target: "claude-dan@example.com.json")])
    }

    @Test func addedAccountsThatArePausedOrHaveNoEmailGetNoBrowserSignIn() {
        let noEmail = PoolAccountInput(id: "/h/.codex-new", kind: .codex, name: "New", email: nil)
        let members = [member("ann@example.com", .claude), member("bob@example.com", .claude, disabled: true)]
        let rows = PoolAccounts.addedNeedingSignIn([bob.id, noEmail.id], accounts: [ann, bob, noEmail], members: members)
        #expect(rows.map(\.account.id) == [noEmail.id])
        guard case .blocked(let message) = PoolAccounts.toggle(rows[0]) else {
            Issue.record("an added account without an email must explain why it cannot sign in")
            return
        }
        #expect(message.contains("New"))
        #expect(PoolAccounts.addedNeedingSignIn([], accounts: [ann, bob, noEmail], members: members).isEmpty)
    }
}
