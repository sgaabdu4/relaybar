import Foundation

public enum PoolStep: String, Codable, Sendable {
    case keychainAccessKey
    case keychainManagementSecret
    case helperFolder
    case helperAgent
    case updateAgent
    case tunnelAgent
    case remoteHelper
    case keepOn
    case linuxClient
    case hubFolders
    case terminalCommands
    case t3Entries
    case t3UsageSource
    case t3Default
}

extension PoolStep {
    public var isRemote: Bool { [.remoteHelper, .keepOn, .linuxClient].contains(self) }
}

public struct PoolKeepOn: Codable, Equatable, Sendable {
    public var linger = false
    public var masked: [String] = []

    public init(linger: Bool = false, masked: [String] = []) {
        self.linger = linger
        self.masked = masked
    }

    public var isEmpty: Bool { !linger && masked.isEmpty }

    public mutating func add(_ changes: PoolKeepOn) {
        linger = linger || changes.linger
        masked += changes.masked.filter { !masked.contains($0) }
    }
}

public struct PoolLinuxClient: Codable, Equatable, Sendable {
    public var host: String
    public var folders: [String]
    public var linger: Bool
    public var hubKey = false
    public var hubCreated: [String] = []
    public var t3Entries = false
    public var t3DefaultSet = false
    public var previousSelection: String?
    public var t3Secrets: [String] = []
    public var t3SecretsFolder = false
    public var t3SettingsCreated = false
    public var claudeInstalled = false
    public var codexInstalled = false
    public var codexProfile = false
    public var antigravityInstalled = false
    public var antigravityProfile = false
    public var codexFolder = false
    public var t3Installed = false
    public var t3Service = false
    public var t3Host: String?
    public var tailscaleInstalled = false
    public var t3Session: String?
    public var t3Binary: String?
    public var kept: [PoolKeptFile] = []
    public var createdFolders: [String] = []
    public var needsRepoint = false
    public var loginsReplaced: Bool { kept.contains { $0.edited } }
    public var canLinkT3: Bool { t3Session != nil || t3Installed || t3Service || t3Binary != nil || t3Entries }

    public init(host: String, folders: [String] = [], linger: Bool = false) {
        self.host = host
        self.folders = folders
        self.linger = linger
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        host = try values.decode(String.self, forKey: .host)
        folders = try values.decodeIfPresent([String].self, forKey: .folders) ?? []
        linger = try values.decodeIfPresent(Bool.self, forKey: .linger) ?? false
        hubKey = try values.decodeIfPresent(Bool.self, forKey: .hubKey) ?? false
        hubCreated = try values.decodeIfPresent([String].self, forKey: .hubCreated) ?? []
        t3Entries = try values.decodeIfPresent(Bool.self, forKey: .t3Entries) ?? false
        t3DefaultSet = try values.decodeIfPresent(Bool.self, forKey: .t3DefaultSet) ?? false
        previousSelection = try values.decodeIfPresent(String.self, forKey: .previousSelection)
        t3Secrets = try values.decodeIfPresent([String].self, forKey: .t3Secrets) ?? []
        t3SecretsFolder = try values.decodeIfPresent(Bool.self, forKey: .t3SecretsFolder) ?? false
        t3SettingsCreated = try values.decodeIfPresent(Bool.self, forKey: .t3SettingsCreated) ?? false
        claudeInstalled = try values.decodeIfPresent(Bool.self, forKey: .claudeInstalled) ?? false
        codexInstalled = try values.decodeIfPresent(Bool.self, forKey: .codexInstalled) ?? false
        codexProfile = try values.decodeIfPresent(Bool.self, forKey: .codexProfile) ?? false
        antigravityInstalled = try values.decodeIfPresent(Bool.self, forKey: .antigravityInstalled) ?? false
        antigravityProfile = try values.decodeIfPresent(Bool.self, forKey: .antigravityProfile) ?? false
        codexFolder = try values.decodeIfPresent(Bool.self, forKey: .codexFolder) ?? false
        t3Installed = try values.decodeIfPresent(Bool.self, forKey: .t3Installed) ?? false
        t3Service = try values.decodeIfPresent(Bool.self, forKey: .t3Service) ?? false
        t3Host = try values.decodeIfPresent(String.self, forKey: .t3Host)
        tailscaleInstalled = try values.decodeIfPresent(Bool.self, forKey: .tailscaleInstalled) ?? false
        t3Session = try values.decodeIfPresent(String.self, forKey: .t3Session)
        t3Binary = try values.decodeIfPresent(String.self, forKey: .t3Binary)
        kept = try values.decodeIfPresent([PoolKeptFile].self, forKey: .kept) ?? []
        createdFolders = try values.decodeIfPresent([String].self, forKey: .createdFolders) ?? []
        needsRepoint = try values.decodeIfPresent(Bool.self, forKey: .needsRepoint) ?? false
    }
}

public enum PoolOrderMode: String, Codable, Equatable, Sendable {
    case automatic
    case manual
}

public enum PoolMovePhase: String, Codable, Sendable {
    case preparing
    case switched
}

public struct PoolMoveOld: Codable, Equatable, Sendable {
    public var ssh: String?
    public var tailscale: String?
    public var keepOn: PoolKeepOn
    public var helperRemoved = false

    public init(ssh: String?, tailscale: String?, keepOn: PoolKeepOn, helperRemoved: Bool = false) {
        self.ssh = ssh
        self.tailscale = tailscale
        self.keepOn = keepOn
        self.helperRemoved = helperRemoved
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ssh = try values.decodeIfPresent(String.self, forKey: .ssh)
        tailscale = try values.decodeIfPresent(String.self, forKey: .tailscale)
        keepOn = try values.decodeIfPresent(PoolKeepOn.self, forKey: .keepOn) ?? PoolKeepOn()
        helperRemoved = try values.decodeIfPresent(Bool.self, forKey: .helperRemoved) ?? false
    }

    public var runsOnThisMac: Bool { ssh == nil }

    public var asState: PoolState {
        var state = PoolState(ssh: ssh)
        state.tailscale = tailscale
        state.keepOn = keepOn
        return state
    }
}

public struct PoolMove: Codable, Equatable, Sendable {
    public var target: String?
    public var phase: PoolMovePhase
    public var old: PoolMoveOld?
    public var claimed = false
    public var newKeepOn = PoolKeepOn()

    public init(
        target: String?, phase: PoolMovePhase, old: PoolMoveOld?, claimed: Bool = false, newKeepOn: PoolKeepOn = PoolKeepOn()
    ) {
        self.target = target
        self.phase = phase
        self.old = old
        self.claimed = claimed
        self.newKeepOn = newKeepOn
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        target = try values.decodeIfPresent(String.self, forKey: .target)
        phase = try values.decode(PoolMovePhase.self, forKey: .phase)
        old = try values.decodeIfPresent(PoolMoveOld.self, forKey: .old)
        claimed = try values.decodeIfPresent(Bool.self, forKey: .claimed) ?? false
        newKeepOn = try values.decodeIfPresent(PoolKeepOn.self, forKey: .newKeepOn) ?? PoolKeepOn()
    }
}

public struct PoolState: Codable, Equatable, Sendable {
    public var ssh: String?
    public var tailscale: String?
    public var joined = false
    public var steps: [PoolStep] = []
    public var previousSelection: String?
    public var defaultKept = false
    public var hubFolders: [String] = []
    public var keepOn = PoolKeepOn()
    public var linuxClients: [PoolLinuxClient] = []
    public var usageSourceAdded = false
    public var t3SettingsCreated = false
    public var order: [String: [String]] = [:]
    public var orderMode = PoolOrderMode.automatic
    public var move: PoolMove?
    public var pausing: [String] = []

    public init(ssh: String? = nil, joined: Bool = false) {
        self.ssh = ssh
        self.joined = joined
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ssh = try values.decodeIfPresent(String.self, forKey: .ssh)
        tailscale = try values.decodeIfPresent(String.self, forKey: .tailscale)
        joined = try values.decodeIfPresent(Bool.self, forKey: .joined) ?? false
        steps = try values.decodeIfPresent([PoolStep].self, forKey: .steps) ?? []
        previousSelection = try values.decodeIfPresent(String.self, forKey: .previousSelection)
        defaultKept = try values.decodeIfPresent(Bool.self, forKey: .defaultKept) ?? false
        hubFolders = try values.decodeIfPresent([String].self, forKey: .hubFolders) ?? []
        keepOn = try values.decodeIfPresent(PoolKeepOn.self, forKey: .keepOn) ?? PoolKeepOn()
        linuxClients = try values.decodeIfPresent([PoolLinuxClient].self, forKey: .linuxClients) ?? []
        usageSourceAdded = try values.decodeIfPresent(Bool.self, forKey: .usageSourceAdded) ?? false
        t3SettingsCreated = try values.decodeIfPresent(Bool.self, forKey: .t3SettingsCreated) ?? false
        order = try values.decodeIfPresent([String: [String]].self, forKey: .order) ?? [:]
        orderMode = (try? values.decodeIfPresent(PoolOrderMode.self, forKey: .orderMode)) ?? .automatic
        move = try? values.decodeIfPresent(PoolMove.self, forKey: .move)
        pausing = (try? values.decodeIfPresent([String].self, forKey: .pausing)) ?? []
    }

    public var runsOnThisMac: Bool { ssh == nil }

    public var tailscaleRoute: PoolRoute? {
        guard let address = tailscale else { return nil }
        guard let ssh, !address.contains("@") else { return PoolRoute(address) }
        return PoolRoute(ssh, hostName: address)
    }

    public var tunnelRoute: PoolRoute? { tailscaleRoute ?? ssh.map { PoolRoute($0) } }

    public var hubRoutes: [PoolRoute] { [tailscaleRoute, ssh.map { PoolRoute($0) }].compactMap { $0 } }

    private static let stateLock = NSLock()

    public static func load(_ paths: PoolPaths) -> PoolState? {
        guard let data = try? Data(contentsOf: paths.state) else { return nil }
        return try? JSONDecoder().decode(PoolState.self, from: data)
    }

    @discardableResult
    public static func update<T>(_ paths: PoolPaths, _ body: (inout PoolState) throws -> T) throws -> T? {
        try stateLock.withLock {
            guard var state = load(paths) else { return nil }
            let result = try body(&state)
            try state.save(paths)
            return result
        }
    }

    public func save(_ paths: PoolPaths) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try PoolFile.write(try encoder.encode(self), to: paths.state, backup: false)
    }

    public func saveOrRemove(_ paths: PoolPaths) throws {
        if steps.isEmpty, move == nil {
            PoolFile.remove(paths.state)
        } else {
            try save(paths)
        }
    }

    public mutating func record(_ step: PoolStep) {
        if !steps.contains(step) { steps.append(step) }
    }
}

public struct PoolEnvironment: Sendable {
    public var paths: PoolPaths
    public var uid: UInt32
    public var run: CommandRunner
    public var http: HTTPClient
    public var trash: @Sendable (URL) throws -> Void
    public var script: Data?
    public var t3Installed: Bool
    public var openURL: @Sendable (URL) -> Void
    public var pause: @Sendable (TimeInterval) async -> Void
    public let t3Flow = T3Flow()

    public init(
        home: URL, uid: UInt32, run: @escaping CommandRunner, http: @escaping HTTPClient, trash: @escaping @Sendable (URL) throws -> Void,
        script: Data?, t3Installed: Bool, openURL: @escaping @Sendable (URL) -> Void = { _ in },
        pause: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    ) {
        self.paths = PoolPaths(home: home)
        self.uid = uid
        self.run = run
        self.http = http
        self.trash = trash
        self.script = script
        self.t3Installed = t3Installed
        self.openURL = openURL
        self.pause = pause
    }

    public static func live(script: URL?, t3Installed: Bool, openURL: @escaping @Sendable (URL) -> Void) -> PoolEnvironment {
        PoolEnvironment(
            home: FileManager.default.homeDirectoryForCurrentUser, uid: getuid(), run: PoolProcess.run, http: PoolHTTP.live,
            trash: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
            script: script.flatMap { try? Data(contentsOf: $0) }, t3Installed: t3Installed, openURL: openURL)
    }

    public var t3: T3Settings { T3Settings(home: paths.home, flow: t3Flow) }
    public var keychain: PoolKeychain { PoolKeychain(run: run) }
    public var domain: String { "gui/\(uid)" }
}

public struct PoolRoute: Equatable, Sendable, ExpressibleByStringLiteral {
    public let host: String
    public let hostName: String?

    public init(_ host: String, hostName: String? = nil) {
        self.host = host
        self.hostName = hostName
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }
}

public enum PoolSSH {
    public static func override(hostName: String?) -> [String] {
        hostName.map { ["-o", "HostName=\($0)"] } ?? []
    }

    public static func options(connectTimeout: Int = 10) -> [String] {
        ["-o", "BatchMode=yes", "-o", "ConnectTimeout=\(connectTimeout)", "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=2"]
    }

    public static func command(
        host: String, hostName: String? = nil, script: String, stdin: Data? = nil, connectTimeout: Int = 10, limit: TimeInterval = 120
    ) -> Command {
        Command(
            "/usr/bin/ssh",
            options(connectTimeout: connectTimeout) + override(hostName: hostName) + ["--", host, "sh -c " + Shell.quote(script)],
            stdin: stdin, limit: limit)
    }
}
