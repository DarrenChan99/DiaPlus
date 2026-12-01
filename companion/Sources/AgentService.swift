// The on-device AI helper (Contents/Helpers/diaplus-agent). launchd owns its socket and
// starts it on the first connect from Dia+; it exits after 10 idle minutes, so it costs
// nothing until "Organize Tabs with AI" is used. Installed with the patch, removed on
// Restore Original.
import Foundation

enum AgentService {
    static let label = "io.github.darrenchan99.diaplus.agent"
    static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var helper: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/diaplus-agent") }
    private static var domain: String { "gui/\(getuid())" }

    static func install() {
        // The helper needs macOS 26 (MLX); dev builds may not bundle it.
        guard ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)),
              FileManager.default.isExecutableFile(atPath: helper.path) else { return }
        let sock = PatchEngine.supportDir.appendingPathComponent("agent.sock")
        try? FileManager.default.createDirectory(at: PatchEngine.supportDir, withIntermediateDirectories: true)
        let agent: [String: Any] = [
            "Label": label,
            "ProgramArguments": [helper.path],
            "Sockets": ["Listener": ["SockPathName": sock.path, "SockPathMode": 0o600]],
            "ProcessType": "Interactive",
        ]
        try? FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        (agent as NSDictionary).write(to: plist, atomically: true)
        launchctl(["bootout", "\(domain)/\(label)"])
        launchctl(["bootstrap", domain, plist.path])
    }

    static func uninstall() {
        launchctl(["bootout", "\(domain)/\(label)"])
        try? FileManager.default.removeItem(at: plist)
    }

    private static func launchctl(_ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run(); p.waitUntilExit()
    }
}
