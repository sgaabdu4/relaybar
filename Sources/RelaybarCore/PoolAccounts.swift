import Foundation

public struct PoolAccountInput: Equatable, Sendable {
    public let id: String
    public let kind: PoolKind
    public let name: String
    public let email: String?

    public init(id: String, kind: PoolKind, name: String, email: String?) {
        self.id = id
        self.kind = kind
        self.name = name
        self.email = email
    }
}

public enum PoolAccountState: Equatable, Sendable {
    case active
    case paused
    case signedOut
    case notInHelper
}

public struct PoolAccountRow: Equatable, Sendable {
    public let account: PoolAccountInput
    public let state: PoolAccountState
    public let credential: PoolCredential?
    public let canPause: Bool
}

public enum PoolAccountAction: Equatable, Sendable {
    case pause(String)
    case resume(String)
    case signIn(PoolKind, target: String? = nil)
    case blocked(String)
}

public struct PoolAccountOffer: Equatable, Sendable {
    public let account: PoolAccountInput
    public let title: String
    public let addButton = "Add"
    public let declineButton = "Not now"
}

public enum PoolAccounts {
    public static func rows(accounts: [PoolAccountInput], members: [PoolMember]) -> [PoolAccountRow] {
        let matched: [(PoolAccountInput, PoolMember?)] = accounts.map { account in
            (
                account,
                members.first {
                    $0.credential.kind == account.kind && !$0.credential.email.isEmpty
                        && $0.credential.email.lowercased() == account.email?.lowercased()
                }
            )
        }
        func state(_ member: PoolMember?) -> PoolAccountState {
            guard let member else { return .notInHelper }
            switch member.state {
            case .paused: return .paused
            case .signedOut: return .signedOut
            case .active, .unavailable: return .active
            }
        }
        return matched.map { account, member in
            let activeInKind = matched.filter { $0.0.kind == account.kind && state($0.1) == .active }.count
            return PoolAccountRow(
                account: account, state: state(member), credential: member?.credential,
                canPause: state(member) == .active && activeInKind > 1)
        }
    }

    private static func missingEmailMessage(_ account: PoolAccountInput) -> String {
        "Relaybar could not read an email address for \(account.name). Sign in locally again so Relaybar can match it."
    }

    public static func toggle(_ row: PoolAccountRow) -> PoolAccountAction {
        switch row.state {
        case .notInHelper, .signedOut:
            guard row.account.email != nil else { return .blocked(missingEmailMessage(row.account)) }
            return .signIn(row.account.kind, target: row.state == .signedOut ? row.credential?.name : nil)
        case .paused: return .resume(row.credential?.name ?? "")
        case .active:
            guard row.canPause, let name = row.credential?.name else {
                return .blocked(lastAccountMessage(row.account.kind))
            }
            return .pause(name)
        }
    }

    public static func reSignInRows(accounts: [PoolAccountInput], members: [PoolMember]) -> [PoolAccountRow] {
        rows(accounts: accounts, members: members).filter { $0.credential != nil }
    }

    public static func addedNeedingSignIn(_ ids: [String], accounts: [PoolAccountInput], members: [PoolMember]) -> [PoolAccountRow] {
        rows(accounts: accounts, members: members).filter {
            ids.contains($0.account.id) && ($0.state == .notInHelper || $0.state == .signedOut)
        }
    }

    public static func reSignIn(_ row: PoolAccountRow) -> PoolAccountAction {
        guard row.account.email != nil else { return .blocked(missingEmailMessage(row.account)) }
        return .signIn(row.account.kind, target: row.credential?.name)
    }

    public static func combined(accounts: [PoolAccountInput], members: [PoolMember]) -> [PoolAccountInput] {
        rows(accounts: accounts, members: members).filter { $0.state == .active }.map(\.account)
    }

    public static func lastAccountMessage(_ kind: PoolKind) -> String {
        "This is the last \(kind.displayName) account in use. Keep at least one account on."
    }

    public static func canPause(_ name: String, in credentials: [PoolCredential]) -> Bool {
        guard let kind = credentials.first(where: { $0.name == name })?.kind else { return false }
        return credentials.contains { $0.kind == kind && $0.name != name && !$0.disabled && !$0.needsSignIn }
    }

    public static func assuming(_ action: PoolAccountAction, in members: [PoolMember]) -> [PoolMember] {
        guard case .pause(let name) = action else { return members }
        return members.map { $0.credential.name == name ? PoolMember(credential: $0.credential, state: .paused) : $0 }
    }

    public static func apply(_ action: PoolAccountAction, management: PoolManagement) async throws {
        switch action {
        case .pause(let name): try await management.setPaused(name: name, paused: true)
        case .resume(let name): try await management.setPaused(name: name, paused: false)
        case .signIn, .blocked: break
        }
    }

    public static func offers(known: Set<String>, current: [PoolAccountInput]) -> [PoolAccountOffer] {
        current.filter { !known.contains($0.id) }.map {
            PoolAccountOffer(account: $0, title: "Add \($0.name) to All accounts?")
        }
    }
}
