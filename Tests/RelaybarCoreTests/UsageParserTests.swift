import Foundation
import Testing

@testable import RelaybarCore

struct UsageParserTests {
    private func json(_ text: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    @Test func claudeLimitsGiveSessionAndWeekly() throws {
        let body = try json(
            """
            {"limits": [
              {"kind": "session", "percent": 14, "resets_at": "2030-01-01T10:00:00.002866+00:00"},
              {"kind": "weekly_all", "percent": 75, "resets_at": "2030-01-05T09:00:00+00:00"},
              {"kind": "weekly_scoped", "percent": 3, "resets_at": "2030-01-05T09:00:00+00:00"}
            ]}
            """)
        guard case .ok(let session, let weekly, _) = UsageParser.claude(body) else {
            Issue.record("not ok")
            return
        }
        #expect(session?.left == 86)
        #expect(weekly?.left == 25)
        #expect(session?.resetsAt == Date(timeIntervalSince1970: 1_893_492_000))
    }

    @Test func claudeFallsBackToOlderFields() throws {
        let body = try json(#"{"five_hour": {"utilization": 40.4}, "seven_day": {"utilization": 99.6}}"#)
        guard case .ok(let session, let weekly, _) = UsageParser.claude(body) else {
            Issue.record("not ok")
            return
        }
        #expect(session?.left == 60)
        #expect(weekly?.left == 0)
        #expect(session?.resetsAt == nil)
    }

    @Test func codexWeeklyOnlyPlan() throws {
        let body = try json(
            #"{"rate_limit": {"primary_window": {"used_percent": 29, "limit_window_seconds": 604800, "reset_at": 1893492000}}}"#)
        #expect(
            UsageParser.codex(body)
                == .ok(session: nil, weekly: Window(used: 29, resetsAt: Date(timeIntervalSince1970: 1_893_492_000))))
    }

    @Test func codexSplitsFiveHourAndWeekly() throws {
        let body = try json(
            """
            {"rate_limit": {
              "primary_window": {"used_percent": 10, "limit_window_seconds": 18000},
              "secondary_window": {"used_percent": 60, "limit_window_seconds": 604800}
            }}
            """)
        #expect(UsageParser.codex(body) == .ok(session: Window(used: 10, resetsAt: nil), weekly: Window(used: 60, resetsAt: nil)))
    }

    @Test func codexLogUsesTheLatestCodexLimits() {
        let lines = [
            #"{"payload": {"type": "token_count", "rate_limits": {"limit_id": "codex", "primary": {"used_percent": 20, "window_minutes": 10080}}}}"#,
            #"{"payload": {"type": "message"}}"#,
            #"{"payload": {"type": "token_count", "rate_limits": {"limit_id": "codex", "primary": {"used_percent": 28, "window_minutes": 10080, "resets_at": 1893492000}}}}"#,
            #"{"payload": {"type": "token_count", "rate_limits": {"limit_id": "review", "primary": {"used_percent": 90, "window_minutes": 10080}}}}"#,
        ]
        let result = UsageParser.codexLog(Data(lines.joined(separator: "\n").utf8))
        #expect(result == .ok(session: nil, weekly: Window(used: 28, resetsAt: Date(timeIntervalSince1970: 1_893_492_000))))
    }

    @Test(arguments: [
        (401, nil as String?, FetchResult.expired),
        (403, nil, .expired),
        (429, "0", .rateLimited(retryAfter: nil)),
        (429, "30", .rateLimited(retryAfter: 30)),
        (500, nil, .failed),
    ])
    func statusCodes(status: Int, retryAfter: String?, expected: FetchResult) {
        #expect(UsageParser.response(status: status, body: Data(), retryAfter: retryAfter, parse: UsageParser.claude) == expected)
    }

    @Test func passedResetMeansFull() {
        #expect(Window(used: 90, resetsAt: Date(timeIntervalSinceNow: -60)).left == 100)
        #expect(Window(used: 90, resetsAt: Date(timeIntervalSinceNow: 60)).left == 10)
        #expect(Window(used: 130, resetsAt: nil).left == 0)
    }

    @Test func antigravitySummaryParsesGeminiThirdPartyAndArgon() {
        let summary = Data(
            """
            {"response": {"groups": [
              {"displayName": "Gemini Models", "buckets": [
                {"bucketId": "gemini-5h", "window": "5h", "remainingFraction": 0.82, "resetTime": "2030-01-01T10:00:00Z"},
                {"bucketId": "gemini-weekly", "window": "weekly", "remainingFraction": 0.65, "resetTime": "2030-01-05T09:00:00Z"}
              ]},
              {"displayName": "Gemini 4 Argon", "buckets": [
                {"bucketId": "argon-weekly", "window": "weekly", "remainingFraction": 0.40, "resetTime": "2030-01-05T09:00:00Z"}
              ]},
              {"displayName": "Claude and GPT models", "buckets": [
                {"bucketId": "3p-5h", "window": "5h", "remainingFraction": 0.91},
                {"bucketId": "3p-weekly", "window": "weekly", "remainingFraction": 0.77}
              ]}
            ]}}
            """.utf8)
        #expect(UsageParser.isCompleteAntigravitySummary(summary))
        guard case .ok(let session, let weekly, let extras) = UsageParser.antigravityQuotaSummary([summary]) else {
            Issue.record("not ok")
            return
        }
        #expect(session?.left == 82)
        #expect(session?.resetsAt == Date(timeIntervalSince1970: 1_893_492_000))
        #expect(weekly?.left == 65)
        #expect(extras.map(\.label) == ["Argon", "3p 5h", "3p 7d"])
        #expect(extras.map(\.window.left) == [40, 91, 77])
    }

    @Test func antigravityStarterMergesAndSkipsMissingFractions() {
        let daily = Data(
            """
            {"groups": [
              {"displayName": "Gemini Models", "buckets": [
                {"bucketId": "gemini-weekly", "window": "weekly", "remainingFraction": 0.50}
              ]},
              {"displayName": "Claude and GPT models", "buckets": [
                {"bucketId": "3p-5h", "window": "5h"},
                {"bucketId": "3p-weekly", "window": "weekly", "disabled": true, "remainingFraction": 0.1}
              ]}
            ]}
            """.utf8)
        let prod = Data(
            """
            {"groups": [
              {"displayName": "Gemini Models", "buckets": [
                {"bucketId": "gemini-weekly", "window": "weekly", "remainingFraction": 1.0},
                {"bucketId": "gemini-5h", "window": "5h", "remainingFraction": 0.9}
              ]}
            ]}
            """.utf8)
        #expect(!UsageParser.isCompleteAntigravitySummary(daily))
        guard case .ok(let session, let weekly, let extras) = UsageParser.antigravityQuotaSummary([daily, prod]) else {
            Issue.record("not ok")
            return
        }
        #expect(session?.left == 90)
        #expect(weekly?.left == 50)
        #expect(extras.isEmpty)
        #expect(UsageParser.antigravityQuotaSummary([Data("{}".utf8)]) == .failed)
        #expect(UsageParser.antigravityProject(Data(#"{"cloudaicompanionProject":"proj-1"}"#.utf8)) == "proj-1")
        #expect(UsageParser.antigravityProject(Data("{}".utf8)) == nil)
    }

    @Test func antigravityCLIParsesUsageCommandOutput() {
        let cli = Data(
            """
            {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
              {"name":"Gemini Models","buckets":[
                {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.98,"reset_time":"2030-01-05T09:00:00Z"},
                {"id":"gemini-5h","window":"5h","remaining_fraction":0.93,"reset_time":"2030-01-01T10:00:00Z"}
              ]},
              {"name":"Claude and GPT models","buckets":[
                {"id":"3p-weekly","window":"weekly","remaining_fraction":0.99},
                {"id":"3p-5h","window":"5h","remaining_fraction":0.95}
              ]}
            ]}}}
            """.utf8)
        guard case .ok(let session, let weekly, let extras) = UsageParser.antigravityCLI(cli) else {
            Issue.record("not ok")
            return
        }
        #expect(session?.left == 93)
        #expect(weekly?.left == 98)
        #expect(extras.map(\.label) == ["3p 5h", "3p 7d"])
        #expect(extras.map(\.window.left) == [95, 99])
        #expect(UsageParser.antigravityCLI(Data(#"{"status":"ERROR"}"#.utf8)) == .failed)
        #expect(UsageParser.antigravityCLI(Data(#"{"status":"ERROR","message":"OAuth request timed out"}"#.utf8)) == .failed)
        #expect(UsageParser.antigravityCLI(Data(#"{"status":"ERROR","message":"UNAUTHENTICATED: please sign in"}"#.utf8)) == .expired)
    }

    @Test func barWindowsRespectsWeeklyOnlyToggle() {
        let session = Window(used: 18, resetsAt: nil)
        let weekly = Window(used: 4, resetsAt: nil)
        #expect(Window.barWindows(session: session, weekly: weekly, weeklyOnly: false) == [session, weekly])
        #expect(Window.barWindows(session: session, weekly: weekly, weeklyOnly: true) == [weekly])
        #expect(Window.barWindows(session: session, weekly: nil, weeklyOnly: true).isEmpty)
        #expect(Window.barWindows(session: nil, weekly: nil, weeklyOnly: true).isEmpty)
    }

    @Test func completeAntigravitySummaryDoesNotRequireRemovedArgonBucket() {
        let standardOnly = Data(
            """
            {"groups":[
              {"displayName":"Gemini Models","buckets":[
                {"bucketId":"gemini-5h","remainingFraction":0.9},
                {"bucketId":"gemini-weekly","remainingFraction":0.8}
              ]},
              {"displayName":"Claude and GPT models","buckets":[
                {"bucketId":"3p-5h","remainingFraction":0.95},
                {"bucketId":"3p-weekly","remainingFraction":0.99}
              ]}
            ]}
            """.utf8)
        let partial = Data(
            """
            {"groups":[
              {"displayName":"Gemini Models","buckets":[
                {"bucketId":"gemini-5h","remainingFraction":0.9}
              ]}
            ]}
            """.utf8)
        #expect(UsageParser.isCompleteAntigravitySummary(standardOnly))
        #expect(!UsageParser.isCompleteAntigravitySummary(partial))
    }
}
