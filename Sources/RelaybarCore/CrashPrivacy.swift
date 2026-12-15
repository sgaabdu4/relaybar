import Foundation

public struct CrashPrivacy: Sendable {
    private let home: String
    private let names: [String]

    public init(home: String, names: [String]) {
        self.home = home
        self.names = Set(names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 3 })
            .sorted { $0.count > $1.count }
    }

    public func scrub(_ text: String) -> String {
        var result = text.replacingOccurrences(
            of: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, with: "[email]", options: .regularExpression)
        if !home.isEmpty { result = result.replacingOccurrences(of: home, with: "~") }
        result = result.replacingOccurrences(of: #"/(Users|home)/[^/\s"']+"#, with: "~", options: .regularExpression)
        for name in names {
            result = result.replacingOccurrences(
                of: #"(?<![\p{L}\p{N}_])"# + NSRegularExpression.escapedPattern(for: name) + #"(?![\p{L}\p{N}_])"#,
                with: "[name]", options: [.regularExpression, .caseInsensitive])
        }
        return result
    }
}
