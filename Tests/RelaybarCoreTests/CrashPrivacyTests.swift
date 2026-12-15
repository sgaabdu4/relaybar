import Testing

@testable import RelaybarCore

struct CrashPrivacyTests {
    private let privacy = CrashPrivacy(home: "/Users/sam", names: ["sam", "Sam Lee", "Sam's MacBook Pro", "homebox", "ab", " "])

    @Test func removesEmailsPathsAndNames() {
        let text =
            "Sign-in for sam.lee+work@example.co.uk failed on homebox at /Users/sam/Library/x and /home/pat/.codex, from Sam's MacBook Pro"
        #expect(privacy.scrub(text) == "Sign-in for [email] failed on [name] at ~/Library/x and ~/.codex, from [name]")
    }

    @Test func keepsCodeAndShortWordsAsTheyAre() {
        let text =
            "Fatal error: Index out of range in PoolOrder.plan(kind:) from SampleBuffer.swift, unhomeboxed, at /private/var/folders/ab/T/x"
        #expect(privacy.scrub(text) == text)
    }

    @Test func replacesTheLongestNameFirst() {
        #expect(privacy.scrub("SAM LEE opened it") == "[name] opened it")
    }
}
