import Foundation

/// A fixed path for figg-mcp that survives moving, renaming or rebuilding
/// Figg.app. Claude stores the server's absolute path when it is
/// connected; pointing it at the app bundle broke the connection ("its
/// command wasn't found") whenever the app moved. figg instead hands Claude
/// a symlink in its own data folder and repoints it at the running app's
/// figg-mcp on every launch, so opening figg once after a move heals it.
public enum MCPLauncher {
    /// `~/Library/Application Support/figg/bin/figg-mcp`.
    public static func standardLink(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Application Support/figg/bin/figg-mcp")
    }

    /// Points `link` at `server`, replacing whatever was there (a stale link
    /// or a file), and returns `link`. Swapped in with one rename, so a
    /// Claude starting the server meanwhile sees the old or the new target,
    /// never nothing.
    @discardableResult
    public static func update(link: URL, to server: URL) throws -> URL {
        let fm = FileManager.default
        if (try? fm.destinationOfSymbolicLink(atPath: link.path)) == server.path { return link }
        try fm.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        let staging = link.deletingLastPathComponent().appendingPathComponent(".figg-mcp-\(UUID().uuidString)")
        try fm.createSymbolicLink(atPath: staging.path, withDestinationPath: server.path)
        guard rename(staging.path, link.path) == 0 else {
            let code = errno
            try? fm.removeItem(at: staging)
            throw CocoaError(.fileWriteUnknown, userInfo: [
                NSLocalizedDescriptionKey: "Could not update \(link.path): \(String(cString: strerror(code)))",
            ])
        }
        return link
    }
}
