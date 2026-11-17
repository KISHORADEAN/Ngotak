import AppKit

enum LaunchAtLogin {
    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.ngotak.app.plist")
    }

    static func set(_ enabled: Bool) {
        if enabled {
            enable()
        } else {
            disable()
        }
    }

    private static func enable() {
        guard let executable = Bundle.main.executablePath else { return }
        let plist: [String: Any] = [
            "Label": "com.ngotak.app",
            "ProgramArguments": [executable, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist,
                                                             format: .xml,
                                                             options: 0) else {
            return
        }
        try? FileManager.default.createDirectory(at: agentURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: agentURL, options: .atomic)
        run("/bin/launchctl", ["bootout", "gui/\(getuid())/com.ngotak.app"])
        run("/bin/launchctl", ["bootstrap", "gui/\(getuid())", agentURL.path])
    }

    private static func disable() {
        run("/bin/launchctl", ["bootout", "gui/\(getuid())/com.ngotak.app"])
        try? FileManager.default.removeItem(at: agentURL)
    }

    private static func run(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}
