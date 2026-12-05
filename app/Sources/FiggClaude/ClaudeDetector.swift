import Foundation

/// Whether one Claude app can read figg's meetings yet.
public enum ClaudeLink: Equatable, Sendable {
    case notInstalled
    case notConnected
    case connected
    /// A figg entry is there but Claude cannot start it: its command is
    /// gone (Figg.app moved, renamed or rebuilt) or it is not figg's own
    /// server. `ClaudeStatus` says which.
    case broken
}

public struct ClaudeStatus: Equatable, Sendable {
    public var desktop: ClaudeLink
    public var code: ClaudeLink
    /// The `claude` command, when Claude Code is installed.
    public var codeCLI: URL?
    /// Why `desktop` or `code` is `.broken`, for the user.
    public var desktopProblem: String?
    public var codeProblem: String?

    public init(desktop: ClaudeLink, code: ClaudeLink, codeCLI: URL? = nil,
                desktopProblem: String? = nil, codeProblem: String? = nil) {
        self.desktop = desktop
        self.code = code
        self.codeCLI = codeCLI
        self.desktopProblem = desktopProblem
        self.codeProblem = codeProblem
    }

    /// Something is installed and not connected, or connected but broken:
    /// worth suggesting.
    public var canSuggest: Bool {
        [desktop, code].contains { $0 == .notConnected || $0 == .broken }
    }
}

/// Finds Claude Desktop and Claude Code on this Mac and whether figg is
/// connected to each, by reading their own config files. Local file reads
/// only; nothing is sent anywhere, and nothing here writes.
public struct ClaudeDetector: Sendable {
    public static let desktopBundleID = "com.anthropic.claudefordesktop"

    let home: URL
    let desktopInstalled: @Sendable () -> Bool

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                desktopInstalled: @escaping @Sendable () -> Bool) {
        self.home = home
        self.desktopInstalled = desktopInstalled
    }

    public func status() -> ClaudeStatus {
        let cli = codeCLI()
        let desktop: (ClaudeLink, String?) = desktopInstalled() ? desktopLink() : (.notInstalled, nil)
        let code: (ClaudeLink, String?) = cli == nil ? (.notInstalled, nil) : codeLink()
        return ClaudeStatus(desktop: desktop.0, code: code.0, codeCLI: cli,
                            desktopProblem: desktop.1, codeProblem: code.1)
    }

    /// What a set of figg entries adds up to: broken if any is (Claude
    /// starts every entry, so one bad one shows Claude's error even when
    /// another works), connected if there is one, else not connected.
    static func link(_ problems: [String?]) -> (ClaudeLink, String?) {
        let found = problems.compactMap { $0 }
        if !found.isEmpty { return (.broken, found.joined(separator: " ")) }
        return problems.isEmpty ? (.notConnected, nil) : (.connected, nil)
    }

    var desktopSupport: URL { home.appendingPathComponent("Library/Application Support/Claude") }

    /// `figg` servers in Claude Desktop's config, and the figg extension
    /// installed from Settings, each checked for a command Claude can run.
    func desktopLink() -> (ClaudeLink, String?) {
        var entries: [String?] = []
        let servers = json(desktopSupport.appendingPathComponent("claude_desktop_config.json"))?["mcpServers"] as? [String: Any] ?? [:]
        for entry in servers where Self.isFigg(entry) {
            entries.append(Self.problem(entry.value).map {
                "Claude Desktop's config has a \"\(entry.key)\" server that \($0). Quit Claude, remove it under Settings, Developer, Edit Config, and reopen Claude."
            })
        }
        // Installed from a .mcpb as "Claude Extensions/local.mcpb.figg.figg",
        // with "Claude Extensions Settings/<same>.json" saying whether it is
        // switched on (seen with Claude Desktop 5.11492).
        let extensions = desktopSupport.appendingPathComponent("Claude Extensions")
        let installed = (try? FileManager.default.contentsOfDirectory(atPath: extensions.path)) ?? []
        for id in installed where id.lowercased().contains(MCPBundle.name) {
            let settings = json(desktopSupport.appendingPathComponent("Claude Extensions Settings/\(id).json"))
            guard settings?["isEnabled"] as? Bool != false else { continue }
            // The unpacked manifest names the command; without one, trust it.
            let manifest = json(extensions.appendingPathComponent(id).appendingPathComponent("manifest.json"))
            let config = (manifest?["server"] as? [String: Any])?["mcp_config"]
            entries.append(config.flatMap(Self.problem).map {
                "The figg meetings extension \($0). Click Repair to install it again."
            })
        }
        return Self.link(entries)
    }

    /// Where the Claude Code installer and package managers put `claude`.
    /// A GUI app has no shell PATH, so these are checked by hand.
    func codeCLI() -> URL? {
        let candidates = [
            home.appendingPathComponent(".local/bin/claude"),
            home.appendingPathComponent(".claude/local/claude"),
            URL(fileURLWithPath: "/opt/homebrew/bin/claude"),
            URL(fileURLWithPath: "/usr/local/bin/claude"),
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// `figg` servers in `~/.claude.json`, for all projects (user scope)
    /// or for any one project, each checked for a command it can run.
    func codeLink() -> (ClaudeLink, String?) {
        guard let config = json(home.appendingPathComponent(".claude.json")) else { return (.notConnected, nil) }
        var entries: [String?] = []
        for entry in config["mcpServers"] as? [String: Any] ?? [:] where Self.isFigg(entry) {
            entries.append(Self.problem(entry.value).map { "Claude Code's \"\(entry.key)\" server \($0). Click Repair to add it again." })
        }
        for (path, project) in config["projects"] as? [String: Any] ?? [:] {
            let servers = (project as? [String: Any])?["mcpServers"] as? [String: Any] ?? [:]
            for entry in servers where Self.isFigg(entry) {
                entries.append(Self.problem(entry.value).map {
                    "Claude Code's \"\(entry.key)\" server for \(path) \($0). Run `claude mcp remove \(entry.key)` in that folder."
                })
            }
        }
        return Self.link(entries)
    }

    /// Why Claude cannot start this figg server, or nil when it can: its
    /// figg-mcp is missing (the app moved or was deleted), or it is not
    /// figg-mcp at all (an older hand-made entry, such as one run by node).
    static func problem(_ server: Any) -> String? {
        guard let server = server as? [String: Any] else { return "is not a valid server entry" }
        let command = server["command"] as? String ?? ""
        let parts = [command] + (server["args"] as? [String] ?? [])
        guard let path = parts.first(where: { $0.contains("figg-mcp") }) else {
            let name = command.isEmpty ? "nothing" : (command as NSString).lastPathComponent
            return "runs \(name), not figg's own server (figg-mcp)"
        }
        // A relative path or bare name is found on Claude's PATH; only an
        // absolute one can be checked here.
        guard path.hasPrefix("/") else { return nil }
        return FileManager.default.isExecutableFile(atPath: path)
            ? nil : "points at \(path), which is no longer there"
    }

    /// Named figg, or running a figg MCP server under another name.
    static func isFigg(_ entry: (key: String, value: Any)) -> Bool {
        if entry.key.lowercased() == "figg" { return true }
        guard let server = entry.value as? [String: Any] else { return false }
        let parts = [server["command"] as? String ?? ""] + (server["args"] as? [String] ?? [])
        return parts.contains { $0.contains("figg-mcp") }
    }

    private func json(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
