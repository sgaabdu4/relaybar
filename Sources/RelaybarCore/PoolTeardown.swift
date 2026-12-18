import Foundation

public struct PoolTeardownReport: Equatable, Sendable {
    public var undone: [PoolStep] = []
    public var failed: [(step: PoolStep, reason: String)] = []
    public var unreachable: String?
    public var unreachableComputers: [String] = []
    public var keysLeft: [String] = []
    public var lingerStays: [String] = []
    public var t3LinkStays: [String] = []
    public var keptBackups: [String] = []
    public var needsPassword: String?

    public init() {}

    public static func == (left: PoolTeardownReport, right: PoolTeardownReport) -> Bool {
        left.undone == right.undone && left.failed.map(\.step) == right.failed.map(\.step)
            && left.unreachable == right.unreachable && left.unreachableComputers == right.unreachableComputers
            && left.keysLeft == right.keysLeft && left.lingerStays == right.lingerStays && left.t3LinkStays == right.t3LinkStays
            && left.keptBackups == right.keptBackups && left.needsPassword == right.needsPassword
    }

    public var finished: Bool { failed.isEmpty }
}

public enum PoolTeardown {
    public static let remoteRemoval =
        "for u in relaybar-helper.service relaybar-helper-update.timer relaybar-tunnel.service; do "
        + "systemctl --user disable --now \"$u\" >/dev/null 2>&1; done; "
        + "rm -f \"$HOME/.config/systemd/user/relaybar-helper.service\" \"$HOME/.config/systemd/user/relaybar-helper-update.service\" "
        + "\"$HOME/.config/systemd/user/relaybar-helper-update.timer\" \"$HOME/.config/systemd/user/relaybar-tunnel.service\"; "
        + "systemctl --user daemon-reload >/dev/null 2>&1; rm -rf \"$HOME/.local/share/relaybar-helper\" \"$HOME/.local/share/relaybar\"; "
        + "d=\"$HOME/.ssh\"; f=\"$d/authorized_keys\"; if [ -f \"$f\" ] && [ ! -L \"$f\" ]; then umask 077; "
        + "t=$(mktemp \"$d/.relaybar.XXXXXX\") && awk '$NF ~ /^relaybar-client:/ { next } { print }' \"$f\" > \"$t\" "
        + "&& { cmp -s \"$t\" \"$f\" || cat \"$t\" > \"$f\"; }; rm -f \"$t\"; fi; "
        + "s=$(systemctl --user is-active relaybar-helper.service 2>/dev/null); case \"$s\" in inactive|failed) k=1;; *) k=0;; esac; "
        + "if [ ! -e \"$HOME/.local/share/relaybar-helper\" ] && [ $k = 1 ] "
        + "&& ! { command -v pgrep >/dev/null 2>&1 && pgrep -f \"$HOME/.local/share/relaybar-helper/\" >/dev/null 2>&1; }; then :; "
        + "else echo \"failed: the helper is still installed there\" >&2; exit 1; fi"

    public static func run(
        _ env: PoolEnvironment, sudoPassword: String? = nil, progress: (PoolStep) -> Void = { _ in }
    ) -> PoolTeardownReport {
        var report = PoolTeardownReport()
        guard var state = PoolState.load(env.paths) else { return report }
        if state.move != nil {
            let settled = PoolMove.settleForStop(state, env, sudoPassword: sudoPassword)
            state.move = PoolState.load(env.paths)?.move
            switch settled {
            case .done:
                state.move = nil
                try? state.save(env.paths)
            case .needsPassword(let host):
                report.needsPassword = host
                report.failed.append((.keepOn, PoolKeepOnError.needsPassword(host).localizedDescription))
            case .unreachable(let host):
                report.unreachable = host
                report.failed.append((.remoteHelper, "\(host) did not answer."))
            }
        }
        let reversed = Array(state.steps.reversed())
        for step in reversed.filter({ $0 == .linuxClient }) + reversed.filter({ $0 != .linuxClient }) {
            progress(step)
            do {
                if step == .linuxClient {
                    try removeComputers(&state, env, report: &report)
                } else {
                    try undo(step, state: state, env, sudoPassword: sudoPassword)
                }
                state.steps.removeAll { $0 == step }
                report.undone.append(step)
                try state.save(env.paths)
            } catch {
                report.failed.append((step, error.localizedDescription))
                if step == .remoteHelper { report.unreachable = state.ssh }
                if case PoolKeepOnError.needsPassword(let host) = error { report.needsPassword = host }
            }
        }
        try? state.saveOrRemove(env.paths)
        return report
    }

    public static func forgetRemote(_ env: PoolEnvironment) -> PoolTeardownReport {
        guard var state = PoolState.load(env.paths) else { return PoolTeardownReport() }
        state.steps.removeAll { $0.isRemote }
        state.move = nil
        state.keepOn = PoolKeepOn()
        state.linuxClients = []
        try? state.saveOrRemove(env.paths)
        return state.steps.isEmpty ? PoolTeardownReport() : run(env)
    }

    private static func viaRoutes(_ state: PoolState, _ env: PoolEnvironment, _ command: (PoolRoute) -> Command) -> CommandResult {
        var first: CommandResult?
        for route in state.hubRoutes {
            let result = env.run(command(route))
            if result.succeeded { return result }
            first = first ?? result
        }
        return first ?? CommandResult()
    }

    private static func removeComputers(_ state: inout PoolState, _ env: PoolEnvironment, report: inout PoolTeardownReport) throws {
        let routes = state.hubRoutes
        var reasons: [String] = []
        for client in state.linuxClients {
            let removal: PoolClientRemoval
            do {
                removal = try PoolJoin.removeLinuxClient(client, hubRoutes: routes, run: env.run)
            } catch {
                report.unreachableComputers.append(client.host)
                reasons.append(error.localizedDescription)
                continue
            }
            if removal.hubKeyProblem != nil { report.keysLeft.append(client.host) }
            if removal.lingerStays { report.lingerStays.append(client.host) }
            if removal.t3LinkStays { report.t3LinkStays.append(client.host) }
            report.keptBackups += removal.keptBackups.map { "\(client.host): \($0)" }
            state.linuxClients.removeAll { $0.host == client.host }
            try state.save(env.paths)
        }
        if !reasons.isEmpty { throw PoolSSHError.failed(reasons.joined(separator: "\n")) }
    }

    static func undo(_ step: PoolStep, state: PoolState, _ env: PoolEnvironment, sudoPassword: String? = nil) throws {
        let paths = env.paths
        switch step {
        case .keychainAccessKey: env.keychain.delete(service: Pool.accessService)
        case .keychainManagementSecret: env.keychain.delete(service: Pool.managementService)
        case .helperFolder: PoolFile.remove(paths.helper)
        case .helperAgent: unload(Pool.helperLabel, env)
        case .updateAgent:
            unload(Pool.updateLabel, env)
            PoolFile.remove(paths.updateScript)
        case .tunnelAgent: unload(Pool.tunnelLabel, env)
        case .remoteHelper:
            guard state.ssh != nil else { return }
            let result = viaRoutes(state, env) { PoolSSH.command(host: $0.host, hostName: $0.hostName, script: remoteRemoval) }
            guard result.succeeded else { throw PoolSSHError.failed(PoolHubPicker.explain(result.error, host: state.ssh ?? "")) }
        case .keepOn:
            guard state.ssh != nil, !state.keepOn.isEmpty else { return }
            let result = viaRoutes(state, env) {
                PoolRemote.restoreSleepCommand(host: $0.host, hostName: $0.hostName, keep: state.keepOn, password: sudoPassword)
            }
            guard result.succeeded else {
                let host = state.ssh ?? ""
                if result.status == PoolRemote.needsPasswordStatus { throw PoolKeepOnError.needsPassword(host) }
                throw PoolSSHError.failed(PoolHubPicker.explain(result.error, host: host))
            }
        case .linuxClient: break
        case .hubFolders:
            for name in state.hubFolders {
                let folder = paths.home.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: folder.path) { try env.trash(folder) }
            }
        case .terminalCommands:
            for file in [paths.claudePlus, paths.codexPlus, paths.agyPlus, paths.claudeAll, paths.codexAll] where PoolFile.isOwned(file) {
                PoolFile.remove(file)
            }
            PoolFile.remove(paths.codexModels)
            PoolFile.remove(paths.antigravityLauncher.deletingLastPathComponent())
        case .t3Entries:
            try env.t3.removePoolEntries()
            if state.t3SettingsCreated { env.t3.removeIfEmpty() }
        case .t3UsageSource: try env.t3.removeUsageSource()
        case .t3Default:
            try env.t3.restoreDefault(to: state.previousSelection)
        }
    }

    private static func unload(_ label: String, _ env: PoolEnvironment) {
        _ = env.run(Command("/bin/launchctl", ["bootout", "\(env.domain)/\(label)"], limit: 30))
        PoolFile.remove(env.paths.agent(label))
    }
}

public enum PoolKeepOnError: Error, Equatable, LocalizedError {
    case needsPassword(String)

    public var errorDescription: String? {
        switch self {
        case .needsPassword(let host):
            return "Sleep is still off on \(host). Relaybar needs your password there to turn it back on."
        }
    }
}

public enum PoolSSHError: Error, Equatable, LocalizedError {
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .failed(let message): return message
        }
    }
}
