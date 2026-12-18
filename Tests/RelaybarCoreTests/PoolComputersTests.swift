import Testing

@testable import RelaybarCore

struct PoolComputersTests {
    private func model(
        _ state: PoolState, kinds: [PoolKind] = [], expired: [String] = [], t3: Bool = true, reachable: Bool = true,
        hasOrder: Bool = true, offer: Bool = false
    ) -> PoolComputersModel {
        PoolComputers.model(
            state: state, kinds: kinds, expiredT3Hosts: expired, t3Installed: t3, hubReachable: reachable, hasOrder: hasOrder,
            movedOffer: offer)
    }

    private func hub(joined: Bool = false) -> PoolState {
        var state = PoolState(ssh: "homebox", joined: joined)
        state.tailscale = "100.64.0.9"
        return state
    }

    @Test func theCloudCountsAccountsByKindAndSkipsEmptyKinds() {
        let counts = model(hub(), kinds: [.claude, .codex, .claude, .claude, .codex]).counts
        #expect(counts.map(\.text) == ["3 Claude", "2 Codex"])
    }

    @Test func routesFollowTailscaleOnTheHubAndOnEachComputer() {
        var state = hub()
        var away = PoolLinuxClient(host: "laptop")
        away.tailscaleInstalled = true
        state.linuxClients = [away, PoolLinuxClient(host: "desk")]
        let result = model(state)
        #expect(result.hubRoute == .tailscale)
        #expect(result.computers.map(\.route) == [.tailscale, .homeNetwork])
        #expect(model(PoolState(ssh: "homebox")).hubRoute == .homeNetwork)
    }

    @Test func aComputerShowsItsMostUrgentT3Status() {
        var repoint = PoolLinuxClient(host: "a")
        repoint.needsRepoint = true
        repoint.t3Session = "s"
        var linked = PoolLinuxClient(host: "b")
        linked.t3Session = "s"
        var expired = PoolLinuxClient(host: "c")
        expired.t3Session = "s"
        var unlinked = PoolLinuxClient(host: "d")
        unlinked.t3Installed = true
        var state = hub()
        state.linuxClients = [repoint, linked, expired, unlinked, PoolLinuxClient(host: "e")]
        let statuses = model(state, expired: ["c"]).computers.map(\.status)
        #expect(statuses == [.needsNewAddress, .t3Linked, .t3LinkExpired, .t3NotLinked, .connected])
        #expect(statuses.map(\.isProblem) == [true, false, true, false, false])
    }

    @Test func linkingT3NeedsT3OnThisMac() {
        var client = PoolLinuxClient(host: "a")
        client.t3Installed = true
        var state = hub()
        state.linuxClients = [client]
        #expect(model(state).computers[0].canLinkT3)
        #expect(!model(state, t3: false).computers[0].canLinkT3)
        #expect(model(state, t3: false).computers[0].status == .t3NotLinked)
    }

    @Test func theHubMenuShowsMovedHelperAndTailscaleOnlyWhenTheyApply() {
        #expect(model(hub()).hubActions == [.addAccount, .changeOrder, .moveHelper])
        #expect(model(PoolState(ssh: "homebox")).hubActions == [.addAccount, .changeOrder, .moveHelper, .useAwayFromHome])
        #expect(model(hub(), hasOrder: false).hubActions == [.addAccount, .moveHelper])
        let lost = model(hub(joined: true), reachable: false).hubActions
        #expect(lost == [.addAccount, .connectToNewComputer])
        #expect(!model(hub(joined: true), reachable: false, offer: true).hubActions.contains(.connectToNewComputer))
        #expect(!model(hub(joined: true)).hubActions.contains(.connectToNewComputer))
        #expect(model(hub(), reachable: false).hubReachable == false)
    }

    @Test func thisMacIsACardOnlyWhenTheHelperRunsElsewhere() {
        #expect(model(hub()).thisMac?.status == .connected)
        var added = hub()
        added.usageSourceAdded = true
        #expect(model(added).thisMac?.status == .t3Linked)
        let local = model(PoolState())
        #expect(local.thisMac == nil)
        #expect(local.hubName == "This Mac")
    }
}
