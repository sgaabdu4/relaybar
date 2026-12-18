import Foundation

public struct PoolSecrets: Equatable, Sendable {
    public let accessKey: String
    public let managementSecret: String

    public init(accessKey: String, managementSecret: String) {
        self.accessKey = accessKey
        self.managementSecret = managementSecret
    }

    public static func generate(random: () -> Data = { PoolSecrets.systemRandom(32) }) -> PoolSecrets {
        PoolSecrets(accessKey: hex(random()), managementSecret: hex(random()))
    }

    public static func systemRandom(_ count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: 0...255, using: &generator) })
    }

    static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}

public enum PoolConflict: Equatable, Sendable {
    case foreignHelperFolder(String)
    case portInUse(Int)

    public var message: String {
        switch self {
        case .foreignHelperFolder(let path):
            return
                "A CLIProxyAPI setup that Relaybar did not make already exists at \(path). Relaybar left it alone. Stop that setup or move it, then try again."
        case .portInUse(let port):
            return
                "Another program already answers on port \(port), so Relaybar left it alone. Stop that program (for example a Homebrew CLIProxyAPI), then try again."
        }
    }
}

public enum PoolConfig {
    public static func conflict(paths: PoolPaths, portAnswers: Bool) -> PoolConflict? {
        if FileManager.default.fileExists(atPath: paths.state.path) { return nil }
        if FileManager.default.fileExists(atPath: paths.config.path) { return .foreignHelperFolder(paths.helper.path) }
        return portAnswers ? .portInUse(Pool.port) : nil
    }

    public static func helperYAML(secrets: PoolSecrets, authDir: String, port: Int = Pool.port) -> String {
        """
        # \(PoolFile.marker). Relaybar replaces this file when it sets the helper up again.
        config-version: 8
        server:
          host: "127.0.0.1"
          port: \(port)
        management:
          allow-remote: false
          secret-key: "\(secrets.managementSecret)"
          disable-control-panel: true
        access:
          api-keys:
            - "\(secrets.accessKey)"
        routing:
          strategy: "round-robin"
          session-affinity: true
          session-affinity-ttl: "1h"
          session-affinity-subagents: true
          session-affinity-rebind-on: "quota"
          retry:
            request-retry: 3
            max-retry-interval: 30
        oauth:
          auth-dir: "\(escape(authDir))"
        observability:
          logs:
            logging-to-file: false
            request-log: false
          usage:
            usage-statistics-enabled: false
        plugins:
          enabled: false

        """
    }

    static let keychainKeyCommand = ["/usr/bin/security", "find-generic-password", "-s", Pool.accessService, "-w"]

    static func codexProvider(keyCommand: [String]?) -> [(String, String)] {
        let command = keyCommand ?? keychainKeyCommand
        let arguments = command.dropFirst().map { "\"\(escape($0))\"" }.joined(separator: ",")
        return [
            ("model_provider", "\"relaybar\""),
            ("model_providers.relaybar.name", "\"All accounts\""),
            ("model_providers.relaybar.base_url", "\"http://127.0.0.1:\(Pool.port)/v1\""),
            ("model_providers.relaybar.wire_api", "\"responses\""),
            ("model_providers.relaybar.requires_openai_auth", "false"),
            ("model_providers.relaybar.supports_websockets", "true"),
            ("model_providers.relaybar.auth.command", "\"\(escape(command[0]))\""),
            ("model_providers.relaybar.auth.args", "[\(arguments)]"),
        ]
    }

    public static func claudePlus(keyCommand: String? = nil, binary: String? = nil) -> String {
        let read = keyCommand ?? "/usr/bin/security find-generic-password -s \"\(Pool.accessService)\" -w"
        let program = binary.map { "\"\($0)\"" } ?? "claude"
        return "#!/bin/sh\n# \(PoolFile.marker).\n"
            + "key=$(\(read)) || { echo \"Relaybar could not read its access key.\" >&2; exit 1; }\n"
            + "ANTHROPIC_BASE_URL=\"http://127.0.0.1:\(Pool.port)\" ANTHROPIC_AUTH_TOKEN=\"$key\" exec \(program) \"$@\"\n"
    }

    public static func codexPlus(keyCommand: [String]? = nil, binary: String? = nil, models: String? = nil) -> String {
        let program = binary.map { "\"\($0)\"" } ?? "codex"
        let overrides = codexProvider(keyCommand: keyCommand).map { "-c " + Shell.quote("\($0.0)=\($0.1)") }.joined(separator: " ")
        guard let models else { return "#!/bin/sh\n# \(PoolFile.marker).\nexec \(program) \(overrides) \"$@\"\n" }
        let read = (keyCommand ?? keychainKeyCommand).map(Shell.quote)
            .joined(separator: " ")
        let catalog = Shell.quote("model_catalog_json=\"\(escape(models))\"")
        return """
            #!/bin/sh
            # \(PoolFile.marker).
            list=\(Shell.quote(models))
            tool=$(command -v \(program))
            if [ ! -s "$list" ] || [ -n "$(find "$list" -mmin +360 2>/dev/null)" ] || [ "$tool" -nt "$list" ]; then
              [ -s "$list" ] && touch "$list"
              (
                dir=$(mktemp -d "${TMPDIR:-/tmp}/relaybar.XXXXXX") || exit 1
                trap 'rm -rf "$dir"' EXIT
                key=$(\(read)) || exit 1
                version=$(\(program) --version 2>/dev/null | awk 'END { print $NF }')
                printf 'header = "Authorization: Bearer %s"\\n' "$key" | curl -sf --max-time 20 -K - -o "$dir/all" "\(Pool.base.absoluteString)/v1/models" &&
                  printf 'header = "Authorization: Bearer %s"\\n' "$key" | curl -sf --max-time 20 -K - -o "$dir/codex" "\(Pool.base.absoluteString)/v1/models?client_version=$version" &&
                  /usr/bin/osascript -l JavaScript -e '\(gptOnlyScript)' "$dir/all" "$dir/codex" "$list"
              ) </dev/null >/dev/null 2>&1 &
            fi
            if [ -s "$list" ]; then exec \(program) \(overrides) -c \(catalog) "$@"; fi
            exec \(program) \(overrides) "$@"

            """
    }

    private static let gptOnlyScript = [
        "function run(a) {",
        "ObjC.import(\"Foundation\");",
        "const read = (p) => JSON.parse($.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null).js);",
        "const gpt = read(a[0]).data.filter((m) => m.owned_by === \"openai\").map((m) => m.id);",
        "const catalog = read(a[1]);",
        "catalog.models = catalog.models.filter((m) => gpt.includes(m.slug));",
        "if (!catalog.models.length) throw new Error(\"no GPT models\");",
        "if (!$(JSON.stringify(catalog)).writeToFileAtomicallyEncodingError(a[2], true, $.NSUTF8StringEncoding, null)) throw new Error(\"not written\");",
        "}",
    ].joined(separator: " ")

    public static func agyPlus(keyCommand: String? = nil, binary: String? = nil) -> String {
        let read = keyCommand ?? "/usr/bin/security find-generic-password -s \"\(Pool.accessService)\" -w"
        let program = binary.map { "\"\($0)\"" } ?? "agy"
        let base = Pool.base.absoluteString
        return """
            #!/bin/sh
            # \(PoolFile.marker).
            key=$(\(read)) || { echo "Relaybar could not read its access key." >&2; exit 1; }
            models=$(printf 'header = "Authorization: Bearer %s"\\n' "$key" | curl -q -sf --noproxy '*' --max-time 10 -K - "\(base)/v1/models" |
              tr '{' '\\n' | grep '"owned_by": *"antigravity"' | sed -n 's/.*"id": *"\\([^"]*\\)".*/\\1/p' | paste -sd, -)
            if [ -z "$models" ]; then
              echo "Relaybar found no Antigravity models in the combined accounts. Check that the helper runs and has an Antigravity account." >&2
              exit 1
            fi
            PATH="$HOME/.local/bin:$PATH"
            export AGY_LLM_GATEWAY_URL="\(base)" AGY_LLM_GATEWAY_API_KEY="$key" AGY_LLM_GATEWAY_MODELS="$models" AGY_ACP_ENABLE_GATEWAY_AUTH=true
            exec \(program) "$@"

            """
    }

    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}

public struct PoolKeychain: Sendable {
    public let run: CommandRunner

    public init(run: @escaping CommandRunner) {
        self.run = run
    }

    public func store(service: String, secret: String) -> Bool {
        guard secret.allSatisfy({ $0.isHexDigit }), !secret.isEmpty else { return false }
        delete(service: service)
        let line =
            "add-generic-password -a \"\(Pool.keychainAccount)\" -s \"\(service)\" -w \"\(secret)\"\n"
        return run(Command("/usr/bin/security", ["-i"], stdin: Data(line.utf8))).succeeded
    }

    public func read(service: String) -> String? {
        let result = run(Command("/usr/bin/security", ["find-generic-password", "-s", service, "-w"]))
        let secret = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.succeeded && !secret.isEmpty ? secret : nil
    }

    public func delete(service: String) {
        _ = run(Command("/usr/bin/security", ["delete-generic-password", "-s", service]))
    }
}
