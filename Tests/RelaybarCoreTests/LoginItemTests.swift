import Foundation
import Testing

@testable import RelaybarCore

@Suite struct LoginItemTests {
    @Test func registersInstalledAppOnceAndRespectsOptOutAndNonAppPaths() {
        let home = URL(fileURLWithPath: "/Users/sam")
        let systemApp = URL(fileURLWithPath: "/Applications/Relaybar.app")
        let userApp = URL(fileURLWithPath: "/Users/sam/Applications/Relaybar.app")
        let mountedDMG = URL(fileURLWithPath: "/Volumes/Relaybar/Relaybar.app")
        let downloads = URL(fileURLWithPath: "/Users/sam/Downloads/Relaybar.app")
        let translocated = URL(fileURLWithPath: "/private/var/folders/ab/cd/T/AppTranslocation/1234/d/Relaybar.app")
        let devBuild = URL(fileURLWithPath: "/Users/sam/repo/build/Relaybar.app")
        let nested = URL(fileURLWithPath: "/Applications/Other.app/Contents/MacOS/Relaybar.app")
        let traversal = URL(fileURLWithPath: "/Applications/../tmp/Relaybar.app")
        let notBundle = URL(fileURLWithPath: "/Applications/Relaybar")

        #expect(LoginItem.onLaunch(bundleURL: systemApp, home: home, alreadyApplied: false, status: .notRegistered) == .register)
        #expect(LoginItem.onLaunch(bundleURL: userApp, home: home, alreadyApplied: false, status: .notRegistered) == .register)
        #expect(LoginItem.onLaunch(bundleURL: systemApp, home: home, alreadyApplied: true, status: .notRegistered) == .skip)
        #expect(LoginItem.onLaunch(bundleURL: systemApp, home: home, alreadyApplied: false, status: .enabled) == .markHandled)
        #expect(LoginItem.onLaunch(bundleURL: systemApp, home: home, alreadyApplied: false, status: .requiresApproval) == .markHandled)
        #expect(LoginItem.onLaunch(bundleURL: systemApp, home: home, alreadyApplied: false, status: .notFound) == .register)
        #expect(LoginItem.onLaunch(bundleURL: systemApp, home: home, alreadyApplied: true, status: .notFound) == .skip)

        for skipped in [mountedDMG, downloads, translocated, devBuild, nested, traversal, notBundle] {
            #expect(LoginItem.isInstalledApp(skipped, home: home) == false, "\(skipped.path)")
            #expect(LoginItem.onLaunch(bundleURL: skipped, home: home, alreadyApplied: false, status: .notRegistered) == .skip)
            #expect(LoginItem.onLaunch(bundleURL: skipped, home: home, alreadyApplied: false, status: .notFound) == .skip)
        }
    }
}
