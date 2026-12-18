import Foundation
import Testing

@testable import RelaybarCore

struct PoolSetupTests {
    private let t3Path = ".t3/userdata/settings.json"

    private func seeded() throws -> Harness {
        let harness = try Harness()
        try harness.home.write(
            t3Path,
            #"{"theme": "dark", "defaultModelSelection": {"instanceId": "claudeAgent", "model": "m"}, "providerInstances": {}}"#)
        return harness
    }

    private func helperLifecycle(_ harness: Harness, failInstall: Bool = false) {
        let up = Flag()
        let recorder = harness.recorder
        let paths = harness.paths
        recorder.respond = { command in
            if command.executable == "/usr/bin/security", command.arguments == ["find-generic-password", "-s", Pool.accessService, "-w"] {
                return CommandResult(output: "ignored")
            }
            if command.executable == "/bin/sh", command.arguments.dropFirst().first == "install" {
                if failInstall { return CommandResult(status: 1, error: "failed: cannot download CLIProxyAPI\n") }
                up.on = true
            }
            _ = paths
            return CommandResult()
        }
        harness.http.handler = { request in
            guard request.url.path == "/v1/models", up.on else { return nil }
            return HTTPResponse(status: request.headers["Authorization"] == nil ? 401 : 200)
        }
    }

    @Test func combinesOnThisMac() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        let steps = Messages()
        try await PoolSetup(env: harness.env()).combineOnThisMac(progress: { steps.texts.append($0) })
        let state = try #require(PoolState.load(harness.paths))
        #expect(state.runsOnThisMac)
        #expect(
            state.steps == [
                .keychainAccessKey, .keychainManagementSecret, .helperFolder, .helperAgent, .updateAgent, .terminalCommands,
                .t3Entries, .t3Default, .t3UsageSource,
            ])
        #expect(state.previousSelection == #"{"instanceId":"claudeAgent","model":"m"}"#)
        #expect(state.hubFolders.isEmpty)
        #expect(!state.defaultKept)
        #expect(state.usageSourceAdded)
        let config = try String(contentsOf: harness.paths.config, encoding: .utf8)
        #expect(config.contains("host: \"127.0.0.1\""))
        #expect(try FileManager.default.attributesOfItem(atPath: harness.paths.config.path)[.posixPermissions] as? Int == 0o600)
        #expect(try FileManager.default.attributesOfItem(atPath: harness.paths.helper.path)[.posixPermissions] as? Int == 0o700)
        #expect(try String(contentsOf: harness.paths.updateScript, encoding: .utf8) == String(decoding: harness.script, as: UTF8.self))
        #expect(FileManager.default.fileExists(atPath: harness.paths.sandbox.path))
        #expect(FileManager.default.fileExists(atPath: harness.paths.agent(Pool.helperLabel).path))
        #expect(FileManager.default.fileExists(atPath: harness.paths.agent(Pool.updateLabel).path))
        for launcher in [harness.paths.claudePlus, harness.paths.codexPlus, harness.paths.agyPlus] {
            #expect(PoolFile.isOwned(launcher))
            #expect(try FileManager.default.attributesOfItem(atPath: launcher.path)[.posixPermissions] as? Int == 0o755)
        }
        let settings = try harness.home.json(t3Path)
        #expect((settings["defaultModelSelection"] as? [String: String])?["instanceId"] == "claudeAgent_all_accounts")
        #expect((settings["usageLimitSources"] as? [String: Any])?.keys.sorted() == ["relaybar"])
        #expect(harness.recorder.ran("/bin/launchctl", containing: "bootstrap gui/501"))
        #expect(steps.texts.first == "Saving the keys in the Keychain")
        let stored = harness.recorder.commands.filter { $0.arguments == ["-i"] }
        #expect(stored.count == 2)
    }

    @Test func stopsWhatItCombined() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        let setup = PoolSetup(env: harness.env())
        try await setup.combineOnThisMac()
        try Data(#"{"models":[{"slug":"gpt-6-sol"}]}"#.utf8).write(to: harness.paths.codexModels)
        let report = setup.stop()
        #expect(report.finished)
        #expect(!FileManager.default.fileExists(atPath: harness.paths.codexModels.path))
        #expect(PoolState.load(harness.paths) == nil)
        let settings = try harness.home.json(t3Path)
        #expect((settings["defaultModelSelection"] as? [String: String])?["instanceId"] == "claudeAgent")
        #expect((settings["providerInstances"] as? [String: Any])?.isEmpty == true)
        #expect(settings["theme"] as? String == "dark")
        #expect(!FileManager.default.fileExists(atPath: harness.paths.helper.path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.claudePlus.path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.codexPlus.path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.agyPlus.path))
        #expect(harness.trashed.urls.isEmpty)
    }

    @Test func refreshLaunchersUpdatesOnlyRelaybarsCodexPlus() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        let setup = PoolSetup(env: harness.env())
        try await setup.combineOnThisMac()
        try PoolFile.writeOwned(PoolConfig.codexPlus(), to: harness.paths.codexPlus, executable: true)
        PoolFile.remove(harness.paths.claudePlus)
        PoolFile.remove(harness.paths.agyPlus)
        try setup.refreshLaunchers()
        #expect(
            try String(contentsOf: harness.paths.codexPlus, encoding: .utf8)
                == PoolConfig.codexPlus(models: harness.paths.codexModels.path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.claudePlus.path))
        #expect(try String(contentsOf: harness.paths.agyPlus, encoding: .utf8) == PoolConfig.agyPlus())
        try Data("mine\n".utf8).write(to: harness.paths.codexPlus)
        try setup.refreshLaunchers()
        #expect(try String(contentsOf: harness.paths.codexPlus, encoding: .utf8) == "mine\n")
    }

    @Test func refreshUpdatesAgyPlusAndAddsAntigravityEntry() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        let setup = PoolSetup(env: harness.env())
        try await setup.combineOnThisMac()
        var settings = try harness.home.json(t3Path)
        var instances = try #require(settings["providerInstances"] as? [String: Any])
        #expect(instances.keys.sorted() == ["antigravity_all_accounts", "claudeAgent_all_accounts", "codex_all_accounts"])
        instances["antigravity_all_accounts"] = nil
        settings["providerInstances"] = instances
        try JSONSerialization.data(withJSONObject: settings).write(to: harness.home.root.appendingPathComponent(t3Path))
        let old = "#!/bin/sh\n# \(PoolFile.marker).\nexec agy --settings '{\"modelProvider\":\"gemini\"}' \"$@\"\n"
        try PoolFile.writeOwned(old, to: harness.paths.agyPlus, executable: true)
        try setup.refreshLaunchers()
        #expect(try String(contentsOf: harness.paths.agyPlus, encoding: .utf8) == PoolConfig.agyPlus())
        let entry = try #require(
            (try harness.home.json(t3Path)["providerInstances"] as? [String: [String: Any]])?["antigravity_all_accounts"])
        #expect((entry["config"] as? [String: String]) == ["binaryPath": harness.paths.antigravityLauncher.path])
        #expect(
            try FileManager.default.destinationOfSymbolicLink(atPath: harness.paths.antigravityLauncher.path) == harness.paths.agyPlus.path)
        try JSONSerialization.data(withJSONObject: settings).write(to: harness.home.root.appendingPathComponent(t3Path))
        try setup.refreshLaunchers()
        #expect((try harness.home.json(t3Path)["providerInstances"] as? [String: Any])?["antigravity_all_accounts"] == nil)
        try Data("mine\n".utf8).write(to: harness.paths.agyPlus)
        try setup.refreshLaunchers()
        #expect(try String(contentsOf: harness.paths.agyPlus, encoding: .utf8) == "mine\n")
    }

    @Test func aCodexPlusOfAnotherProgramLeavesNoClaudePlus() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        try FileManager.default.createDirectory(at: harness.paths.codexPlus.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("mine\n".utf8).write(to: harness.paths.codexPlus)
        await #expect(throws: (any Error).self) { try await PoolSetup(env: harness.env()).combineOnThisMac() }
        #expect(!FileManager.default.fileExists(atPath: harness.paths.claudePlus.path))
        #expect(try String(contentsOf: harness.paths.codexPlus, encoding: .utf8) == "mine\n")
    }

    @Test func skipsT3WhenItIsNotInstalled() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        try await PoolSetup(env: harness.env(t3: false)).combineOnThisMac()
        let state = try #require(PoolState.load(harness.paths))
        #expect(!state.steps.contains(.t3Entries))
        #expect((try harness.home.json(t3Path)["providerInstances"] as? [String: Any])?.isEmpty == true)
        let mine = "#!/bin/sh\n# \(PoolFile.marker).\necho mine\n"
        try harness.home.write("dotfiles/agy+", mine)
        PoolFile.remove(harness.paths.agyPlus)
        try FileManager.default.createSymbolicLink(
            at: harness.paths.agyPlus, withDestinationURL: harness.home.root.appendingPathComponent("dotfiles/agy+"))
        try PoolSetup(env: harness.env(t3: false)).refreshLaunchers()
        #expect(PoolState.load(harness.paths)?.steps.contains(.t3Entries) == false)
        #expect(!FileManager.default.fileExists(atPath: harness.paths.antigravityLauncher.deletingLastPathComponent().path))
        let settingsFile = harness.home.root.appendingPathComponent(t3Path)
        let good = try Data(contentsOf: settingsFile)
        try Data("{not json".utf8).write(to: settingsFile)
        #expect(throws: T3SettingsError.unreadable) { try PoolSetup(env: harness.env()).refreshLaunchers() }
        #expect(PoolState.load(harness.paths)?.steps.contains(.t3Entries) == false)
        try good.write(to: settingsFile)
        try PoolSetup(env: harness.env()).refreshLaunchers()
        #expect(PoolState.load(harness.paths)?.steps.contains(.t3Entries) == true)
        #expect((try harness.home.json(t3Path)["providerInstances"] as? [String: Any])?.keys.sorted() == ["antigravity_all_accounts"])
        #expect(try String(contentsOf: harness.paths.agyPlus, encoding: .utf8) == mine)
        #expect(PoolFile.isLink(harness.paths.agyPlus))
        #expect(
            try FileManager.default.destinationOfSymbolicLink(atPath: harness.paths.antigravityLauncher.path) == harness.paths.agyPlus.path)
        #expect(PoolState.load(harness.paths)?.t3SettingsCreated == false)
    }

    @Test func stopRemovesT3SettingsThatRefreshMade() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        try await PoolSetup(env: harness.env(t3: false)).combineOnThisMac()
        let settingsFile = harness.home.root.appendingPathComponent(t3Path)
        PoolFile.remove(settingsFile)
        try PoolSetup(env: harness.env()).refreshLaunchers()
        #expect(PoolState.load(harness.paths)?.t3SettingsCreated == true)
        #expect((try harness.home.json(t3Path)["providerInstances"] as? [String: Any])?.keys.sorted() == ["antigravity_all_accounts"])
        let report = PoolSetup(env: harness.env()).stop()
        #expect(report.finished)
        #expect(!FileManager.default.fileExists(atPath: settingsFile.path))
        #expect(!FileManager.default.fileExists(atPath: settingsFile.appendingPathExtension("relaybar-backup").path))
    }

    @Test func rollsBackWhenTheDownloadFails() async throws {
        let harness = try seeded()
        helperLifecycle(harness, failInstall: true)
        await #expect(throws: PoolInstallError.failed("cannot download CLIProxyAPI")) {
            try await PoolSetup(env: harness.env()).combineOnThisMac()
        }
        #expect(PoolState.load(harness.paths) == nil)
        #expect(!FileManager.default.fileExists(atPath: harness.paths.helper.path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.agent(Pool.helperLabel).path))
        #expect(harness.recorder.ran("/usr/bin/security", containing: "delete-generic-password -s Relaybar access key"))
    }

    @Test func rollsBackWhenTheHelperNeverAnswers() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        harness.http.handler = { _ in nil }
        await #expect(throws: PoolSetupError.notAnswering) { try await PoolSetup(env: harness.env()).combineOnThisMac() }
        #expect(PoolState.load(harness.paths) == nil)
    }

    @Test func refusesWithoutTheInstallerOrOnAConflict() async throws {
        let harness = try seeded()
        await #expect(throws: PoolSetupError.missingScript) { try await PoolSetup(env: harness.env(script: false)).combineOnThisMac() }
        try harness.home.write("Library/Application Support/Relaybar/Helper/config.yaml", "mine")
        await #expect(throws: PoolSetupError.self) { try await PoolSetup(env: harness.env()).combineOnThisMac() }
        #expect(PoolState.load(harness.paths) == nil)
        #expect(try String(contentsOf: harness.paths.config, encoding: .utf8) == "mine")
        for error in [PoolSetupError.missingScript, .keychain, .notAnswering, .conflict(.portInUse(8317))] {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }

    @Test func rollsBackWhenTheKeychainRefuses() async throws {
        let harness = try seeded()
        harness.recorder.respond = { command in command.arguments == ["-i"] ? CommandResult(status: 1) : CommandResult() }
        await #expect(throws: PoolSetupError.keychain) { try await PoolSetup(env: harness.env()).combineOnThisMac() }
        #expect(PoolState.load(harness.paths) == nil)
    }

    @Test func rollsBackWhenTheKeychainReturnsAnotherValue() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        harness.recorder.remembersKeys = false
        await #expect(throws: PoolSetupError.keychain) { try await PoolSetup(env: harness.env()).combineOnThisMac() }
        #expect(PoolState.load(harness.paths) == nil)
        #expect(!FileManager.default.fileExists(atPath: harness.paths.helper.path))
        #expect(harness.recorder.ran("/usr/bin/security", containing: "delete-generic-password -s Relaybar access key"))
    }

    @Test func combinesOnAHomeComputer() async throws {
        let harness = try seeded()
        let up = Flag()
        let recorder = harness.recorder
        recorder.respond = { command in
            let text = command.executable == "/usr/bin/ssh" ? remoteScript(command) : ""
            if text.contains("printf %s \"$HOME\"") { return CommandResult(output: "/home/sam") }
            if text.contains("join.json\" ]") { return CommandResult(output: "000") }
            if text.contains("mkdir -m 700") { return CommandResult(output: "claimed") }
            if text.contains("sudo -n") { return CommandResult(status: 1) }
            if command.executable == "/bin/launchctl", command.arguments.first == "bootstrap" { up.on = true }
            return CommandResult()
        }
        harness.http.handler = { request in
            guard request.url.path == "/v1/models", up.on else { return nil }
            return HTTPResponse(status: request.headers["Authorization"] == nil ? 401 : 200)
        }
        let setup = PoolSetup(env: harness.env())
        let sleep = try await setup.combineOnHome(host: "homebox")
        #expect(sleep == .needsPassword)
        let state = try #require(PoolState.load(harness.paths))
        #expect(state.ssh == "homebox")
        #expect(state.steps.starts(with: [.keychainAccessKey, .keychainManagementSecret, .remoteHelper, .tunnelAgent]))
        #expect(FileManager.default.fileExists(atPath: harness.paths.agent(Pool.tunnelLabel).path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.helper.path))
        #expect(setup.stop().finished)
        #expect(recorder.commands.contains { remoteScript($0).contains("rm -rf \"$HOME/.local/share/relaybar-helper\"") })
    }

    @Test func refusesAHomeComputerThatIsTaken() async throws {
        let harness = try seeded()
        harness.recorder.respond = { _ in CommandResult(output: "folder") }
        await #expect(throws: PoolSetupError.self) { _ = try await PoolSetup(env: harness.env()).combineOnHome(host: "homebox") }
        harness.recorder.respond = { _ in CommandResult(output: "401") }
        await #expect(throws: PoolSetupError.conflict(.portInUse(8317))) {
            _ = try await PoolSetup(env: harness.env()).combineOnHome(host: "homebox")
        }
        harness.recorder.respond = { _ in CommandResult(output: "000") }
        harness.http.handler = { _ in HTTPResponse(status: 401) }
        await #expect(throws: PoolSetupError.conflict(.portInUse(8317))) {
            _ = try await PoolSetup(env: harness.env()).combineOnHome(host: "homebox")
        }
        harness.recorder.respond = { command in
            remoteScript(command).contains("mkdir -m 700") ? CommandResult(output: "exists") : CommandResult(output: "000")
        }
        harness.http.handler = { _ in nil }
        await #expect(throws: PoolSetupError.conflict(.foreignHelperFolder("homebox:.local/share/relaybar-helper"))) {
            _ = try await PoolSetup(env: harness.env()).combineOnHome(host: "homebox")
        }
        #expect(!harness.recorder.commands.contains { remoteScript($0).contains("rm -rf") })
        await #expect(throws: PoolInputError.self) { _ = try await PoolSetup(env: harness.env()).combineOnHome(host: "-x") }
        await #expect(throws: PoolSetupError.missingScript) {
            _ = try await PoolSetup(env: harness.env(script: false)).combineOnHome(host: "homebox")
        }
        #expect(PoolState.load(harness.paths) == nil)
    }

    @Test func joinsAnExistingHubInsteadOfReplacingIt() async throws {
        let harness = try seeded()
        let up = Flag()
        let secrets = PoolSecrets(accessKey: String(repeating: "a1", count: 32), managementSecret: String(repeating: "b2", count: 32))
        let join = String(
            decoding: try JSONSerialization.data(withJSONObject: [
                "accessKey": secrets.accessKey, "managementSecret": secrets.managementSecret,
            ]),
            as: UTF8.self)
        harness.recorder.respond = { command in
            let text = command.executable == "/usr/bin/ssh" ? remoteScript(command) : ""
            if text.contains("join.json\" ]") { return CommandResult(output: "ours") }
            if text.contains("cat \"$HOME/.local/share/relaybar-helper/join.json\"") { return CommandResult(output: join) }
            if command.executable == "/bin/launchctl", command.arguments.first == "bootstrap" { up.on = true }
            return CommandResult()
        }
        harness.http.handler = joinedHelper(up: up, secrets: secrets)
        let setup = PoolSetup(env: harness.env())
        #expect(try setup.homeStatus(host: "homebox") == .relaybarHub)
        await #expect(throws: PoolSetupError.hubExists("homebox")) { _ = try await setup.combineOnHome(host: "homebox") }
        let ssh = harness.recorder.commands.filter { $0.executable == "/usr/bin/ssh" }
        #expect(!ssh.contains { remoteScript($0).contains(" install ") || $0.stdin != nil })
        #expect(!ssh.contains { remoteScript($0).contains("mkdir") || remoteScript($0).contains("rm -rf") })
        #expect(PoolState.load(harness.paths) == nil)
        try await setup.join(host: "homebox")
        let state = try #require(PoolState.load(harness.paths))
        #expect(state.joined)
        #expect(!state.steps.contains(.remoteHelper))
        #expect(state.steps.contains(.tunnelAgent))
        #expect(PoolSetupError.hubExists("homebox").errorDescription?.contains("homebox already combines accounts") == true)
    }

    @Test func recordsWhatKeepOnChanged() async throws {
        let harness = try seeded()
        let up = Flag()
        harness.recorder.respond = { command in
            let text = command.executable == "/usr/bin/ssh" ? remoteScript(command) : ""
            if text.contains("printf %s \"$HOME\"") { return CommandResult(output: "/home/sam") }
            if text.contains("join.json\" ]") { return CommandResult(output: "000") }
            if text.contains("mkdir -m 700") { return CommandResult(output: "claimed") }
            if text.contains("lingerNeeded") { return CommandResult(output: "changed:linger\nchanged:sleep.target\n") }
            if command.executable == "/bin/launchctl", command.arguments.first == "bootstrap" { up.on = true }
            return CommandResult()
        }
        harness.http.handler = { request in
            guard request.url.path == "/v1/models", up.on else { return nil }
            return HTTPResponse(status: request.headers["Authorization"] == nil ? 401 : 200)
        }
        let setup = PoolSetup(env: harness.env())
        let sleep = try await setup.combineOnHome(host: "homebox")
        #expect(sleep == .off)
        let state = try #require(PoolState.load(harness.paths))
        #expect(state.keepOn == PoolKeepOn(linger: true, masked: ["sleep.target"]))
        #expect(state.steps.contains(.keepOn))
        #expect(setup.keepOn(password: "pw") == .off)
        #expect(PoolState.load(harness.paths)?.keepOn == PoolKeepOn(linger: true, masked: ["sleep.target"]))
        let report = setup.stop()
        #expect(report.finished)
        let restore = harness.recorder.commands.map(remoteScript).first { $0.contains("systemctl unmask sleep.target") }
        #expect(restore?.contains("loginctl disable-linger") == true)
        #expect(PoolState.load(harness.paths) == nil)
        #expect(setup.keepOn(password: "pw") == nil)
    }

    @Test func stopsBeforeTouchingAnythingWhenT3SettingsAreUnreadable() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        try harness.home.write(t3Path, "{ not json")
        await #expect(throws: T3SettingsError.unreadable) { try await PoolSetup(env: harness.env()).combineOnThisMac() }
        await #expect(throws: T3SettingsError.unreadable) {
            _ = try await PoolSetup(env: harness.env()).combineOnHome(host: "homebox")
        }
        await #expect(throws: T3SettingsError.unreadable) { try await PoolSetup(env: harness.env()).join(host: "homebox") }
        #expect(harness.recorder.commands.isEmpty)
        #expect(PoolState.load(harness.paths) == nil)
        #expect(try String(contentsOf: harness.home.root.appendingPathComponent(t3Path), encoding: .utf8) == "{ not json")
        try await PoolSetup(env: harness.env(t3: false)).combineOnThisMac()
    }

    private func snapshot(_ harness: Harness, _ folders: [String]) throws -> [String: Data] {
        var found: [String: Data] = [:]
        for folder in folders {
            let root = harness.home.root.appendingPathComponent(folder)
            for path in (try? FileManager.default.subpathsOfDirectory(atPath: root.path)) ?? [] {
                found["\(folder)/\(path)"] = try? Data(contentsOf: root.appendingPathComponent(path))
            }
        }
        return found
    }

    @Test func usesYourOwnFolders() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        try harness.home.write(".claude/settings.json", #"{"model":"sample"}"#)
        try harness.home.write(".claude/.credentials.json", #"{"claudeAiOauth":{}}"#)
        try harness.home.write(".claude/rules/style.md", "style")
        try harness.home.write(".codex/config.toml", "model = \"sample\"\n")
        try harness.home.write(".codex/auth.json", #"{"tokens":{}}"#)
        let before = try snapshot(harness, [".claude", ".codex"])
        let setup = PoolSetup(env: harness.env())
        try await setup.combineOnThisMac()
        let state = try #require(PoolState.load(harness.paths))
        #expect(state.hubFolders.isEmpty && !state.steps.contains(.hubFolders))
        for hub in [".claude-hub", ".codex-hub"] {
            #expect(!FileManager.default.fileExists(atPath: harness.home.root.appendingPathComponent(hub).path))
        }
        #expect(try snapshot(harness, [".claude", ".codex"]) == before)
        #expect(try String(contentsOf: harness.paths.claudePlus, encoding: .utf8) == PoolConfig.claudePlus())
        #expect(
            try String(contentsOf: harness.paths.codexPlus, encoding: .utf8) == PoolConfig.codexPlus(models: harness.paths.codexModels.path)
        )
        let instances = try #require(try harness.home.json(t3Path)["providerInstances"] as? [String: [String: Any]])
        let claude = try #require(instances["claudeAgent_all_accounts"])
        let codex = try #require(instances["codex_all_accounts"])
        #expect(claude["displayName"] as? String == "Claude+" && codex["displayName"] as? String == "Codex+")
        #expect((claude["config"] as? [String: String]) == [:])
        #expect((codex["config"] as? [String: String]) == ["binaryPath": harness.paths.codexPlus.path])
        #expect(
            (claude["environment"] as? [[String: Any]])?.map { $0["name"] as? String } == ["ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN"])
        for file in [harness.paths.claudePlus, harness.paths.codexPlus] {
            #expect(try String(contentsOf: file, encoding: .utf8).range(of: "[0-9a-f]{32}", options: .regularExpression) == nil)
        }
        #expect(setup.stop().finished)
        #expect(try snapshot(harness, [".claude", ".codex"]) == before)
        #expect(!FileManager.default.fileExists(atPath: harness.paths.claudePlus.path))
        #expect(harness.trashed.urls.isEmpty)
    }

    @Test func stopsAnEarlierBuildsSetup() async throws {
        let harness = try seeded()
        try harness.home.write(".local/bin/claude-all", "#!/bin/sh\n# \(PoolFile.marker).\n")
        try harness.home.write(".local/bin/codex-all", "#!/bin/sh\n# \(PoolFile.marker).\n")
        try harness.home.folder(".claude-hub")
        try harness.home.folder(".codex-hub")
        var state = PoolState()
        state.steps = [.hubFolders, .terminalCommands]
        state.hubFolders = [".claude-hub", ".codex-hub"]
        try state.save(harness.paths)
        let report = PoolSetup(env: harness.env()).stop()
        #expect(report.finished)
        #expect(!FileManager.default.fileExists(atPath: harness.paths.claudeAll.path))
        #expect(!FileManager.default.fileExists(atPath: harness.paths.codexAll.path))
        #expect(Set(harness.trashed.urls.map(\.lastPathComponent)) == [".claude-hub", ".codex-hub"])
    }

    @Test func readsTheKeysBackFromTheKeychain() throws {
        let harness = try Harness()
        harness.recorder.respond = { command in CommandResult(output: command.arguments.contains(Pool.accessService) ? "key\n" : "secret\n")
        }
        let setup = PoolSetup(env: harness.env())
        #expect(setup.accessKey() == "key")
        #expect(setup.management != nil)
        harness.recorder.respond = { _ in CommandResult(status: 44) }
        #expect(setup.management == nil)
    }

    @Test func refreshesTheUpdateScriptAfterAnAppUpdate() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        try await PoolSetup(env: harness.env()).combineOnThisMac()
        let setup = PoolSetup(env: harness.env())
        #expect(try !setup.refreshUpdateScript())
        try Data("old".utf8).write(to: harness.paths.updateScript)
        #expect(try setup.refreshUpdateScript())
        #expect(try Data(contentsOf: harness.paths.updateScript) == harness.script)
        #expect(try !PoolSetup(env: harness.env(script: false)).refreshUpdateScript())
        var joined = try #require(PoolState.load(harness.paths))
        joined.joined = true
        try joined.save(harness.paths)
        #expect(try !setup.refreshUpdateScript())
        var remote = joined
        remote.joined = false
        remote.ssh = "homebox"
        try remote.save(harness.paths)
        harness.recorder.respond = { _ in CommandResult() }
        #expect(try setup.refreshUpdateScript())
        #expect(harness.recorder.commands.last?.stdin == harness.script)
        remote.tailscale = "100.64.0.7"
        try remote.save(harness.paths)
        #expect(try setup.refreshUpdateScript())
        let viaTailscale = try #require(harness.recorder.commands.last)
        #expect(Array(viaTailscale.arguments.dropLast().suffix(4)) == ["-o", "HostName=100.64.0.7", "--", "homebox"])
    }

    @Test func doesNotAddTheUsageSourceTwice() async throws {
        let harness = try seeded()
        helperLifecycle(harness)
        var existing = PoolState()
        existing.usageSourceAdded = true
        try existing.save(harness.paths)
        try await PoolSetup(env: harness.env()).combineOnThisMac()
        let state = try #require(PoolState.load(harness.paths))
        #expect(!state.steps.contains(.t3UsageSource))
    }
}

final class Messages: @unchecked Sendable {
    var texts: [String] = []
}
