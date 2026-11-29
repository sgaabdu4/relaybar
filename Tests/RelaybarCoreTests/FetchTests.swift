import Foundation
import Testing

@testable import RelaybarCore

struct FetchTests {
    @Test func newClaudeAccountWithoutLoginIsWaitingNotExpired() async {
        #expect(await Fetch.claude(service: "Claude Code-credentials-relaybar-test-\(UUID().uuidString)") == .failed)
    }

    @Test func codexWithoutTokenIsWaitingNotExpired() async throws {
        let home = try Fixture()
        try home.write("auth.json", #"{"tokens": {}}"#)
        #expect(await Fetch.codex(authFile: home.root.appendingPathComponent("auth.json")) == .failed)
    }

    @Test func readsTheNewestCodexSessionInAFolder() throws {
        let home = try Fixture()
        let line = { (used: Int) in #"{"payload": {"rate_limits": {"primary": {"used_percent": \#(used), "window_minutes": 10080}}}}"# }
        try home.write("day/old.jsonl", line(10))
        try home.write("day/new.jsonl", line(42))
        try home.write("day/notes.txt", line(99))
        let old = home.root.appendingPathComponent("day/old.jsonl")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: old.path)
        #expect(
            Fetch.newestCodexLog(in: home.root.appendingPathComponent("day")) == .ok(session: nil, weekly: Window(used: 42, resetsAt: nil)))
    }

    @Test func longCodexLogReadsTheNewestLimits() throws {
        let home = try Fixture()
        let filler = String(
            repeating: #"{"payload": {"type": "message", "text": "\#(String(repeating: "x", count: 200))"}}"# + "\n", count: 500)
        let latest = #"{"payload": {"rate_limits": {"limit_id": "codex", "primary": {"used_percent": 42, "window_minutes": 10080}}}}"#
        try home.write("session.jsonl", filler + latest + "\n")
        #expect(
            Fetch.codexLog(home.root.appendingPathComponent("session.jsonl")) == .ok(session: nil, weekly: Window(used: 42, resetsAt: nil)))
        #expect(Fetch.codexLog(home.root.appendingPathComponent("missing.jsonl")) == nil)
    }

    @Test func antigravityFileTokenReadsQuotaAndHandlesExpiry() async throws {
        let home = try Fixture()
        let future = Date().addingTimeInterval(3600).timeIntervalSince1970 * 1000
        try home.write("acp_token.json", #"{"access_token": "tok-1", "expiry_date": \#(future)}"#)
        let http = FakeHTTP()
        http.handler = { request in
            if request.url.absoluteString.contains("loadCodeAssist") {
                return HTTPResponse(status: 200, body: Data(#"{"cloudaicompanionProject":"p-42"}"#.utf8))
            }
            return HTTPResponse(
                status: 200,
                body: Data(
                    """
                    {"groups":[
                      {"displayName":"Gemini Models","buckets":[
                        {"bucketId":"gemini-5h","window":"5h","remainingFraction":0.75},
                        {"bucketId":"gemini-weekly","window":"weekly","remainingFraction":0.80}
                      ]},
                      {"displayName":"Claude and GPT models","buckets":[
                        {"bucketId":"3p-5h","window":"5h","remainingFraction":0.90},
                        {"bucketId":"3p-weekly","window":"weekly","remainingFraction":0.95}
                      ]}
                    ]}
                    """.utf8))
        }
        let result = await Fetch.antigravity(authFile: home.root.appendingPathComponent("acp_token.json"), http: http.client)
        guard case .ok(let session, let weekly, let extras) = result else {
            Issue.record("not ok: \(result)")
            return
        }
        #expect(session?.left == 75)
        #expect(weekly?.left == 80)
        #expect(extras.map(\.label) == ["3p 5h", "3p 7d"])
        #expect(extras.map(\.window.left) == [90, 95])
        #expect(http.requests.count == 2)
        #expect(http.requests[0].headers["Authorization"] == "Bearer tok-1")
        #expect(http.requests[0].headers["User-Agent"]?.hasPrefix("antigravity/cli/") == true)
        #expect(String(decoding: http.requests[1].body ?? Data(), as: UTF8.self).contains("p-42"))

        let past = Date().addingTimeInterval(-60).timeIntervalSince1970 * 1000
        try home.write("expired.json", #"{"token": {"access_token": "tok-2", "expiry": "2020-01-01T00:00:00Z"}}"#)
        #expect(await Fetch.antigravity(authFile: home.root.appendingPathComponent("expired.json"), http: http.client) == .expired)
        try home.write("expired-ms.json", #"{"access_token": "tok-3", "expiry_date": \#(past)}"#)
        #expect(await Fetch.antigravity(authFile: home.root.appendingPathComponent("expired-ms.json"), http: http.client) == .expired)
        try home.write("empty.json", "{}")
        #expect(await Fetch.antigravity(authFile: home.root.appendingPathComponent("empty.json"), http: http.client) == .failed)
    }

    @Test func antigravityCLIRunsUsageCommandInTempDir() async {
        let recorder = Recorder()
        recorder.respond = { _ in
            CommandResult(
                output:
                    #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-5h","window":"5h","remaining_fraction":0.88},{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.72}]}]}}}"#
            )
        }
        let result = await Fetch.antigravity(authFile: nil, run: recorder.runner, agyPath: "/fake/agy")
        guard case .ok(let session, let weekly, _) = result else {
            Issue.record("not ok: \(result)")
            return
        }
        #expect(session?.left == 88 && weekly?.left == 72)
        let ran = recorder.commands.first
        #expect(ran?.executable == "/fake/agy")
        #expect(ran?.arguments == ["-p", "/usage", "--output-format", "json"])
        #expect(ran?.environment["AGY_CLI_DISABLE_AUTO_UPDATE"] == "true")
        #expect(ran?.directory != nil)

        recorder.respond = { _ in CommandResult(status: 1, error: "UNAUTHENTICATED") }
        #expect(await Fetch.antigravity(authFile: nil, run: recorder.runner, agyPath: "/fake/agy") == .expired)
        recorder.respond = { _ in CommandResult(status: 1, error: "OAuth request timed out") }
        #expect(await Fetch.antigravity(authFile: nil, run: recorder.runner, agyPath: "/fake/agy") == .failed)
    }
}
