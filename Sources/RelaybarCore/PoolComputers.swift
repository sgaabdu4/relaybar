import Foundation

public enum PoolComputerRoute: Equatable, Sendable {
    case tailscale
    case homeNetwork

    public var label: String {
        switch self {
        case .tailscale: "Tailscale"
        case .homeNetwork: "Home network"
        }
    }
}

public enum PoolComputerStatus: Equatable, Sendable {
    case t3Linked
    case t3NotLinked
    case t3LinkExpired
    case needsNewAddress
    case connected

    public var text: String {
        switch self {
        case .t3Linked: "T3 Code linked"
        case .t3NotLinked: "T3 Code not linked"
        case .t3LinkExpired: "T3 Code link expired"
        case .needsNewAddress: "Needs the new helper address"
        case .connected: "Connected"
        }
    }

    public var isProblem: Bool { self == .t3LinkExpired || self == .needsNewAddress }
}

public struct PoolComputerCard: Equatable, Sendable {
    public let host: String?
    public let route: PoolComputerRoute
    public let status: PoolComputerStatus
    public let canLinkT3: Bool
    public let linked: Bool
}

public enum PoolHubAction: Equatable, Sendable {
    case addAccount
    case changeOrder
    case moveHelper
    case useAwayFromHome
    case connectToNewComputer
}

public struct PoolComputersModel: Equatable, Sendable {
    public let hubName: String
    public let hubRoute: PoolComputerRoute
    public let hubReachable: Bool
    public let counts: [PoolKindCount]
    public let thisMac: PoolComputerCard?
    public let computers: [PoolComputerCard]
    public let hubActions: [PoolHubAction]
    public let canAddComputer: Bool
}

public struct PoolKindCount: Equatable, Sendable {
    public let kind: PoolKind
    public let count: Int

    public var text: String { "\(count) \(kind.displayName)" }
}

public enum PoolComputers {
    public static func model(
        state: PoolState, kinds: [PoolKind], expiredT3Hosts: [String], t3Installed: Bool, hubReachable: Bool, hasOrder: Bool,
        movedOffer: Bool
    ) -> PoolComputersModel {
        let route: PoolComputerRoute = state.onTailscale ? .tailscale : .homeNetwork
        let counts = PoolKind.allCases.compactMap { kind -> PoolKindCount? in
            let count = kinds.filter { $0 == kind }.count
            return count == 0 ? nil : PoolKindCount(kind: kind, count: count)
        }
        let mac =
            state.runsOnThisMac
            ? nil
            : PoolComputerCard(
                host: nil, route: route, status: state.usageSourceAdded ? .t3Linked : .connected, canLinkT3: false, linked: false)
        let computers = state.linuxClients.map { client in
            PoolComputerCard(
                host: client.host, route: client.tailscaleInstalled ? .tailscale : .homeNetwork,
                status: status(client, expired: expiredT3Hosts.contains(client.host), t3Installed: t3Installed),
                canLinkT3: t3Installed && client.canLinkT3, linked: client.t3Session != nil)
        }
        var actions: [PoolHubAction] = [.addAccount]
        if hasOrder, !state.joined { actions.append(.changeOrder) }
        if state.canMoveHelper { actions.append(.moveHelper) }
        if state.needsTailscale { actions.append(.useAwayFromHome) }
        if state.joined, !hubReachable, !movedOffer { actions.append(.connectToNewComputer) }
        return PoolComputersModel(
            hubName: state.ssh ?? "This Mac", hubRoute: route, hubReachable: hubReachable, counts: counts, thisMac: mac,
            computers: computers, hubActions: actions, canAddComputer: state.ssh != nil)
    }

    private static func status(_ client: PoolLinuxClient, expired: Bool, t3Installed: Bool) -> PoolComputerStatus {
        if client.needsRepoint { return .needsNewAddress }
        if expired { return .t3LinkExpired }
        if client.t3Session != nil { return .t3Linked }
        if client.canLinkT3 { return .t3NotLinked }
        return .connected
    }
}
