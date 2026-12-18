import Foundation
import Testing

@testable import RelaybarCore

struct PoolConfigTests {
    private let secrets = PoolSecrets(accessKey: String(repeating: "a", count: 64), managementSecret: String(repeating: "b", count: 64))

    @Test func writesTheAgreedSettings() {
        let text = PoolConfig.helperYAML(secrets: secrets, authDir: "/h/Helper/auth")
        let expected = [
            "config-version: 8", "  host: \"127.0.0.1\"", "  port: 8317", "  allow-remote: false", "  disable-control-panel: true",
            "  strategy: \"round-robin\"", "  session-affinity: true", "  session-affinity-ttl: \"1h\"",
            "  session-affinity-subagents: true", "  session-affinity-rebind-on: \"quota\"", "    request-retry: 3",
            "    max-retry-interval: 30", "    logging-to-file: false", "    request-log: false", "    usage-statistics-enabled: false",
            "  auth-dir: \"/h/Helper/auth\"", "  enabled: false", "    - \"\(secrets.accessKey)\"",
            "  secret-key: \"\(secrets.managementSecret)\"",
        ]
        let lines = text.split(separator: "\n").map(String.init)
        for line in expected { #expect(lines.contains(line), "missing \(line)") }
    }

    @Test func hubNeverListensOnTheNetwork() {
        let text = PoolConfig.helperYAML(secrets: secrets, authDir: "/a")
        #expect(text.contains("host: \"127.0.0.1\""))
        #expect(text.contains("allow-remote: false"))
        #expect(!text.contains("0.0.0.0"))
        #expect(!text.contains("allow-remote: true"))
    }

    @Test func makesNewSecretsEachTime() {
        let first = PoolSecrets.generate()
        let second = PoolSecrets.generate()
        #expect(first != second)
        #expect(first.accessKey != first.managementSecret)
        for value in [first.accessKey, first.managementSecret, second.accessKey] {
            #expect(value.count == 64)
            #expect(value.allSatisfy({ $0.isHexDigit }))
        }
        let fixed = PoolSecrets.generate(random: { Data(repeating: 0xab, count: 32) })
        #expect(fixed.accessKey == String(repeating: "ab", count: 32))
    }

    @Test func refusesSomeoneElsesProxy() throws {
        let home = try Fixture()
        let paths = PoolPaths(home: home.root)
        #expect(PoolConfig.conflict(paths: paths, portAnswers: false) == nil)
        #expect(PoolConfig.conflict(paths: paths, portAnswers: true) == .portInUse(8317))
        try home.write("Library/Application Support/Relaybar/Helper/config.yaml", "port: 8317\n")
        let conflict = PoolConfig.conflict(paths: paths, portAnswers: false)
        #expect(conflict == .foreignHelperFolder(paths.helper.path))
        #expect(conflict?.message.contains("did not make") == true)
        try PoolState().save(paths)
        #expect(PoolConfig.conflict(paths: paths, portAnswers: true) == nil)
        #expect(PoolConflict.portInUse(8317).message.contains("8317"))
    }

    private func runLauncher(_ script: String, tool: String, arguments: [String], environment: [String: String] = [:]) throws -> (
        output: [String], home: Fixture
    ) {
        let home = try Fixture()
        try home.write(
            "bin/\(tool)",
            "#!/bin/sh\necho \"BASE=${ANTHROPIC_BASE_URL-unset}\"\necho \"TOKEN=${ANTHROPIC_AUTH_TOKEN-unset}\"\necho \"CLAUDE_DIR=${CLAUDE_CONFIG_DIR-unset}\"\necho \"CODEX_HOME=${CODEX_HOME-unset}\"\nfor a in \"$@\"; do echo \"ARG=$a\"; done\n"
        )
        try home.write("bin/\(tool)+", script)
        for name in [tool, tool + "+"] {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: home.root.appendingPathComponent("bin/\(name)").path)
        }
        let process = Process()
        process.executableURL = home.root.appendingPathComponent("bin/\(tool)+")
        process.arguments = arguments
        var env = ["PATH": home.root.appendingPathComponent("bin").path + ":/usr/bin:/bin", "HOME": home.root.path]
        env.merge(environment) { $1 }
        process.environment = env
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return (String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init), home)
    }

    @Test func launchersSetTheProviderOnlyAtStart() throws {
        let claudeScript = PoolConfig.claudePlus(keyCommand: "echo fixture-key")
        #expect(!claudeScript.contains("CLAUDE_CONFIG_DIR") && !claudeScript.contains("claude-hub"))
        let claude = try runLauncher(claudeScript, tool: "claude", arguments: ["--version"])
        #expect(
            claude.output == ["BASE=http://127.0.0.1:8317", "TOKEN=fixture-key", "CLAUDE_DIR=unset", "CODEX_HOME=unset", "ARG=--version"])
        let written = try FileManager.default.subpathsOfDirectory(atPath: claude.home.root.path).sorted()
        #expect(written == ["bin", "bin/claude", "bin/claude+"])
        let keychain = PoolConfig.claudePlus()
        #expect(keychain.contains("key=$(/usr/bin/security find-generic-password -s \"Relaybar access key\" -w)"))
        #expect(keychain.contains("exec claude \"$@\""))

        let codexScript = PoolConfig.codexPlus()
        #expect(!codexScript.contains("CODEX_HOME") && !codexScript.contains("codex-hub") && !codexScript.contains("Bearer"))
        let codex = try runLauncher(
            codexScript, tool: "codex", arguments: ["app-server", "--listen", "stdio"], environment: ["CODEX_HOME": "/t3/own"])
        let expected = [
            "model_provider=\"relaybar\"", "model_providers.relaybar.name=\"All accounts\"",
            "model_providers.relaybar.base_url=\"http://127.0.0.1:8317/v1\"", "model_providers.relaybar.wire_api=\"responses\"",
            "model_providers.relaybar.requires_openai_auth=false", "model_providers.relaybar.supports_websockets=true",
            "model_providers.relaybar.auth.command=\"/usr/bin/security\"",
            "model_providers.relaybar.auth.args=[\"find-generic-password\",\"-s\",\"Relaybar access key\",\"-w\"]",
        ]
        #expect(Array(codex.output.prefix(4)) == ["BASE=unset", "TOKEN=unset", "CLAUDE_DIR=unset", "CODEX_HOME=/t3/own"])
        #expect(
            Array(codex.output.dropFirst(4)) == expected.flatMap { ["ARG=-c", "ARG=\($0)"] } + [
                "ARG=app-server", "ARG=--listen", "ARG=stdio",
            ])
        #expect(try FileManager.default.subpathsOfDirectory(atPath: codex.home.root.path).sorted() == ["bin", "bin/codex", "bin/codex+"])

        let linux = PoolConfig.codexPlus(
            keyCommand: ["/bin/cat", "/home/sam/.config/relaybar/access-key"], binary: "/home/sam/.local/bin/codex")
        #expect(linux.contains("model_providers.relaybar.auth.command=\"/bin/cat\""))
        #expect(linux.contains("model_providers.relaybar.auth.args=[\"/home/sam/.config/relaybar/access-key\"]"))
        #expect(linux.contains("exec \"/home/sam/.local/bin/codex\" -c"))
        #expect(!linux.contains("fixture-key"))
    }

    private func runAgyPlus(models: String) throws -> (status: Int32, output: [String], error: String, curl: String) {
        let home = try Fixture()
        try home.write("fixtures/models.json", models)
        try home.write(
            "bin/agy",
            "#!/bin/sh\nfor v in AGY_LLM_GATEWAY_URL AGY_LLM_GATEWAY_API_KEY AGY_LLM_GATEWAY_MODELS AGY_ACP_ENABLE_GATEWAY_AUTH; do "
                + "eval \"echo $v=\\${$v-unset}\"; done\nfor a in \"$@\"; do echo \"ARG=$a\"; done\n")
        try home.write(
            "bin/curl", "#!/bin/sh\ncat > \"$HOME/curl.log\"\necho \"$@\" >> \"$HOME/curl.log\"\ncat \"$HOME/fixtures/models.json\"\n")
        try home.write("bin/agy+", PoolConfig.agyPlus(keyCommand: "echo fixture-key"))
        for name in ["agy", "agy+", "curl"] {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: home.root.appendingPathComponent("bin/\(name)").path)
        }
        let process = Process()
        process.executableURL = home.root.appendingPathComponent("bin/agy+")
        process.arguments = ["acp", "--gemini-dir", "/t3/dir"]
        process.environment = ["PATH": home.root.appendingPathComponent("bin").path + ":/usr/bin:/bin", "HOME": home.root.path]
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = error.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let curl = (try? String(contentsOf: home.root.appendingPathComponent("curl.log"), encoding: .utf8)) ?? ""
        return (
            process.terminationStatus, String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init),
            String(decoding: errorData, as: UTF8.self), curl
        )
    }

    @Test func agyPlusOffersOnlyAntigravityModels() throws {
        let run = try runAgyPlus(
            models: #"{"data":[{"id":"gpt-6-sol","owned_by":"openai"},{"created":1,"id":"gemini-4-neon","owned_by":"antigravity"},"#
                + #"{"id":"claude-opus-5-5","owned_by":"anthropic"},{"id": "gemini-4-carbon-low", "owned_by": "antigravity"}]}"#)
        #expect(run.status == 0)
        #expect(
            run.output == [
                "AGY_LLM_GATEWAY_URL=http://127.0.0.1:8317", "AGY_LLM_GATEWAY_API_KEY=fixture-key",
                "AGY_LLM_GATEWAY_MODELS=gemini-4-neon,gemini-4-carbon-low", "AGY_ACP_ENABLE_GATEWAY_AUTH=true", "ARG=acp",
                "ARG=--gemini-dir", "ARG=/t3/dir",
            ])
        #expect(run.curl.contains("header = \"Authorization: Bearer fixture-key\""))
        let curlArguments = run.curl.split(separator: "\n").last.map(String.init) ?? ""
        #expect(curlArguments.hasSuffix("-K - http://127.0.0.1:8317/v1/models"))
        #expect(curlArguments.hasPrefix("-q ") && curlArguments.contains("--noproxy *"))
        #expect(!curlArguments.contains("fixture-key"))

        let none = try runAgyPlus(models: #"{"data":[{"id":"claude-opus-5-5","owned_by":"anthropic"}]}"#)
        #expect(none.status == 1)
        #expect(none.output.isEmpty)
        #expect(none.error.contains("Relaybar found no Antigravity models in the combined accounts."))

        #expect(PoolConfig.agyPlus().contains("key=$(/usr/bin/security find-generic-password -s \"Relaybar access key\" -w)"))
        #expect(PoolConfig.agyPlus(binary: "/home/sam/.local/bin/agy").contains("exec \"/home/sam/.local/bin/agy\" \"$@\""))
    }

    private func runCodexPlus(
        all: String, codex: String, list: String? = nil, listAge: TimeInterval = 0, codexAge: TimeInterval = 0, curlDelay: Int = 0
    ) throws -> (output: [String], list: URL, curl: [String], seconds: TimeInterval) {
        let home = try Fixture()
        let listURL = home.root.appendingPathComponent("Library/Application Support/Relaybar/codex-models.json")
        try home.write("Library/Application Support/Relaybar/pool.json", "{}")
        try home.write("fixtures/all.json", all)
        try home.write("fixtures/codex.json", codex)
        try home.write("tmp/.keep", "")
        try home.write(
            "bin/codex",
            "#!/bin/sh\n[ \"$1\" = --version ] && { echo 'codex-cli 9.8.7'; exit 0; }\nfor a in \"$@\"; do echo \"ARG=$a\"; done\n")
        try home.write(
            "bin/curl",
            "#!/bin/sh\nsleep \(curlDelay)\ncat >> \"$HOME/curl.log\"\nfor a in \"$@\"; do echo \"$a\" >> \"$HOME/curl.log\"; done\nout=\nurl=\n"
                + "while [ $# -gt 0 ]; do case \"$1\" in -o) out=$2; shift;; http*) url=$1;; esac; shift; done\n"
                + "case \"$url\" in *client_version=*) cp \"$HOME/fixtures/codex.json\" \"$out\";; *) cp \"$HOME/fixtures/all.json\" \"$out\";; esac\n"
        )
        let script = PoolConfig.codexPlus(keyCommand: ["/bin/echo", "fixture-key"], models: listURL.path)
        try home.write("bin/codex+", script)
        for name in ["codex", "codex+", "curl"] {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: home.root.appendingPathComponent("bin/\(name)").path)
        }
        if codexAge > 0 {
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: -codexAge)], ofItemAtPath: home.root.appendingPathComponent("bin/codex").path
            )
        }
        if let list {
            try home.write("Library/Application Support/Relaybar/codex-models.json", list)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: listAge > 0 ? -listAge : 60)], ofItemAtPath: listURL.path)
        }
        let process = Process()
        process.executableURL = home.root.appendingPathComponent("bin/codex+")
        process.arguments = ["app-server"]
        process.environment = [
            "PATH": home.root.appendingPathComponent("bin").path + ":/usr/bin:/bin", "HOME": home.root.path,
            "TMPDIR": home.root.appendingPathComponent("tmp").path,
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        let started = Date()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let seconds = Date().timeIntervalSince(started)
        #expect(process.terminationStatus == 0)
        let tmp = home.root.appendingPathComponent("tmp")
        for _ in 0..<(list != nil && listAge == 0 ? 10 : 200) {
            if FileManager.default.fileExists(atPath: home.root.appendingPathComponent("curl.log").path),
                (try FileManager.default.contentsOfDirectory(atPath: tmp.path)) == [".keep"]
            {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        let curl = (try? String(contentsOf: home.root.appendingPathComponent("curl.log"), encoding: .utf8)) ?? ""
        return (
            String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init), listURL,
            curl.split(separator: "\n").map(String.init), seconds
        )
    }

    private static let allModels =
        #"{"data":[{"id":"gpt-6-sol","owned_by":"openai"},{"id":"claude-opus-5-5","owned_by":"anthropic"},{"id":"gemini-4-neon","owned_by":"antigravity"},{"id":"gpt-6-luna","owned_by":"openai"}]}"#
    private static let codexCatalog =
        #"{"models":[{"slug":"gpt-6-sol","visibility":"list","note":"ünï {[\"quoted\"]}"},{"slug":"claude-opus-5-5","visibility":"list"},{"slug":"gemini-4-neon","visibility":"list"},{"slug":"gpt-6-luna","visibility":"hide"}]}"#

    @Test func codexPlusUsesTheGPTListOnlyWhenPresent() throws {
        let first = try runCodexPlus(all: Self.allModels, codex: Self.codexCatalog, curlDelay: 2)
        #expect(first.seconds < 1.5)
        #expect(first.output.count == 17 && first.output.last == "ARG=app-server")
        #expect(!first.output.contains { $0.contains("model_catalog_json") })
        let ready = try runCodexPlus(all: Self.allModels, codex: Self.codexCatalog, list: Self.codexCatalog)
        #expect(ready.output.suffix(3) == ["ARG=-c", "ARG=model_catalog_json=\"\(ready.list.path)\"", "ARG=app-server"])
        #expect(ready.curl.isEmpty)
    }

    @Test func codexPlusRefreshKeepsOnlyGPTModels() throws {
        let run = try runCodexPlus(all: Self.allModels, codex: Self.codexCatalog)
        let written = try JSONSerialization.jsonObject(with: Data(contentsOf: run.list)) as? [String: Any]
        let models = try #require(written?["models"] as? [[String: Any]])
        #expect(models.map { $0["slug"] as? String } == ["gpt-6-sol", "gpt-6-luna"])
        #expect(models.first?["note"] as? String == "ünï {[\"quoted\"]}")
        #expect(run.curl.contains("http://127.0.0.1:8317/v1/models"))
        #expect(run.curl.contains("http://127.0.0.1:8317/v1/models?client_version=9.8.7"))
        #expect(run.curl.contains("header = \"Authorization: Bearer fixture-key\""))
        #expect(!run.curl.contains { $0.hasPrefix("-H") || $0.contains("Bearer") && !$0.hasPrefix("header") })

        let none = try runCodexPlus(all: #"{"data":[{"id":"claude-opus-5-5","owned_by":"anthropic"}]}"#, codex: Self.codexCatalog)
        #expect(!FileManager.default.fileExists(atPath: none.list.path))

        let kept = try runCodexPlus(
            all: "not json", codex: Self.codexCatalog, list: #"{"models":[{"slug":"gpt-old"}]}"#, listAge: 7 * 3600,
            codexAge: 8 * 3600)
        #expect(try String(contentsOf: kept.list, encoding: .utf8) == #"{"models":[{"slug":"gpt-old"}]}"#)
        #expect(kept.curl.contains("http://127.0.0.1:8317/v1/models"))
        #expect(kept.output.contains("ARG=model_catalog_json=\"\(kept.list.path)\""))

        let refreshed = try runCodexPlus(
            all: Self.allModels, codex: Self.codexCatalog, list: #"{"models":[{"slug":"gpt-old"}]}"#, listAge: 7 * 3600,
            codexAge: 8 * 3600)
        let slugs = try (JSONSerialization.jsonObject(with: Data(contentsOf: refreshed.list)) as? [String: Any])?["models"]
        #expect((slugs as? [[String: Any]])?.compactMap { $0["slug"] as? String } == ["gpt-6-sol", "gpt-6-luna"])

        let updatedCodex = try runCodexPlus(
            all: Self.allModels, codex: Self.codexCatalog, list: #"{"models":[{"slug":"gpt-old"}]}"#, listAge: 3600)
        #expect(updatedCodex.curl.contains("http://127.0.0.1:8317/v1/models?client_version=9.8.7"))
        #expect(try String(contentsOf: updatedCodex.list, encoding: .utf8).contains("gpt-6-luna"))
    }

    @Test func settingsAndConfigPointAtTheHelper() throws {
        let fresh = try #require(PoolReplace.claudeSettings(existing: nil, home: "/home/sam"))
        let root = try #require(try JSONSerialization.jsonObject(with: fresh) as? [String: Any])
        #expect(root["apiKeyHelper"] as? String == "/bin/cat '/home/sam/.config/relaybar/access-key'")
        #expect((root["env"] as? [String: String]) == ["ANTHROPIC_BASE_URL": "http://127.0.0.1:8317"])
        #expect(PoolReplace.claudeSettings(existing: Data("{ nope".utf8), home: "/home/sam") == nil)
        #expect(PoolReplace.claudeSettings(existing: Data("[1]".utf8), home: "/home/sam") == nil)
        let text = PoolReplace.codexConfig(existing: "", keyFile: "/home/sam/.config/relaybar/access-key")
        #expect(text.hasPrefix("model_provider = \"relaybar\"\n\n[model_providers.relaybar]\nname = \"All accounts\"\n"))
        #expect(!text.contains("Bearer") && text.hasSuffix("args = [\"/home/sam/.config/relaybar/access-key\"]\n"))
        let dotted = PoolReplace.codexConfig(
            existing:
                "model_providers.relaybar.name = \"x\"\n  model_provider=\"y\"\nmodel_provider_extra = 1\n[a]\nmodel_provider = \"keep\"\n",
            keyFile: "/k")
        #expect(dotted.contains("model_provider_extra = 1") && dotted.contains("[a]\nmodel_provider = \"keep\""))
        #expect(!dotted.contains("= \"x\"") && !dotted.contains("model_provider=\"y\""))

        let quoted = PoolReplace.codexConfig(
            existing: [
                "model = \"m\"", "[\"model_providers\".\"relaybar\"]", "name = \"old1\"", "[model_providers.\"relaybar\".auth]",
                "command = \"old2\"", "[ 'model_providers' . 'relaybar' . 'extra' ]", "x = 1", "[model_providers.other]", "name = \"mine\"",
                "[\"model_providers\"]", "\"relaybar\".name = \"old3\"", "keep = 1", "",
            ].joined(separator: "\n"),
            keyFile: "/k")
        #expect(quoted.contains("model = \"m\"") && quoted.contains("[model_providers.other]\nname = \"mine\""))
        #expect(quoted.contains("[\"model_providers\"]\nkeep = 1"))
        for old in ["old1", "old2", "old3", "'extra'", "x = 1"] { #expect(!quoted.contains(old), "\(old)") }
        #expect(quoted.components(separatedBy: "relaybar]").count == 2)

        let strings = PoolReplace.codexConfig(
            existing: [
                "instructions = \"\"\"", "[model_providers.relaybar]", "model_provider = \"inside\"", "\"\"\"", "after = 1",
                "note = '''one", "[not.a.heading]", "end'''", "[model_providers.relaybar]", "text = \"\"\"", "[other]", "\"\"\"", "[mine]",
                "ok = 2", "",
            ].joined(separator: "\n"),
            keyFile: "/k")
        #expect(strings.contains("instructions = \"\"\"\n[model_providers.relaybar]\nmodel_provider = \"inside\"\n\"\"\"\nafter = 1"))
        #expect(strings.contains("note = '''one\n[not.a.heading]\nend'''"))
        #expect(!strings.contains("text = ") && !strings.contains("[other]") && strings.contains("[mine]\nok = 2"))
        #expect(strings.components(separatedBy: "[model_providers.relaybar]\n").count == 3)
    }

    @Test func keychainWritesGoThroughStandardInput() {
        let recorder = Recorder()
        let keychain = PoolKeychain(run: recorder.runner)
        #expect(keychain.store(service: Pool.accessService, secret: "abcdef0123"))
        let add = recorder.commands.last
        #expect(add?.executable == "/usr/bin/security")
        #expect(add?.arguments == ["-i"])
        let line = String(decoding: add?.stdin ?? Data(), as: UTF8.self)
        #expect(line == "add-generic-password -a \"relaybar\" -s \"Relaybar access key\" -w \"abcdef0123\"\n")
        #expect(recorder.ran("/usr/bin/security", containing: "delete-generic-password -s Relaybar access key"))
        #expect(!keychain.store(service: Pool.accessService, secret: "bad\"quote"))
        #expect(!keychain.store(service: Pool.accessService, secret: ""))
    }

    @Test func keychainReadsAndDeletes() {
        let recorder = Recorder()
        recorder.respond = { _ in CommandResult(output: "secret-value\n") }
        let keychain = PoolKeychain(run: recorder.runner)
        #expect(keychain.read(service: Pool.managementService) == "secret-value")
        recorder.respond = { _ in CommandResult(status: 44) }
        #expect(keychain.read(service: Pool.managementService) == nil)
        keychain.delete(service: Pool.managementService)
        #expect(recorder.ran("/usr/bin/security", containing: "delete-generic-password -s Relaybar management secret"))
    }
}
