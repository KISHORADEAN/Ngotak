import AppKit

enum LaunchAtLogin {
    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.ngotak.app.plist")
    }

    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        if enabled {
            return enable()
        } else {
            return disable()
        }
    }

    /// Aligns the installed LaunchAgent with the saved preference at startup.
    static func reconcile(enabled: Bool) {
        guard enabled else {
            guard FileManager.default.fileExists(atPath: agentURL.path) else { return }
            if !disable() {
                print("Ngotak: launch-at-login could not be disabled")
            }
            return
        }
        guard let executable = Bundle.main.executablePath else {
            print("Ngotak: launch-at-login: executable path unavailable")
            return
        }
        // Already points at this binary: leave the job alone. Re-bootstrapping
        // would start a second instance immediately because RunAtLoad is true.
        if executablePath(inAgentData: try? Data(contentsOf: agentURL)) == executable {
            return
        }
        if !enable() {
            print("Ngotak: launch-at-login could not be enabled")
        }
    }

    static func agentPlist(executable: String) -> [String: Any] {
        [
            "Label": "com.ngotak.app",
            "ProgramArguments": [executable, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
    }

    static func executablePath(inAgentData data: Data?) -> String? {
        guard let data,
              let plist = try? PropertyListSerialization
                  .propertyList(from: data, options: [], format: nil),
              let dictionary = plist as? [String: Any],
              let arguments = dictionary["ProgramArguments"] as? [String] else {
            return nil
        }
        return arguments.first
    }

    private static func enable() -> Bool {
        guard let executable = Bundle.main.executablePath else {
            print("Ngotak: launch-at-login: executable path unavailable")
            return false
        }
        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: agentPlist(executable: executable),
            format: .xml, options: 0) else {
            print("Ngotak: launch-at-login: could not encode LaunchAgent plist")
            return false
        }
        do {
            try FileManager.default.createDirectory(at: agentURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            // Always rewrite so a moved app updates the stale executable path.
            try data.write(to: agentURL, options: .atomic)
        } catch {
            print("Ngotak: launch-at-login: \(error)")
            return false
        }
        // Unload an older registration, but do not bootstrap: RunAtLoad would
        // launch a duplicate copy now. launchd reads the plist at next login.
        _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/com.ngotak.app"])
        return true
    }

    private static func disable() -> Bool {
        run("/bin/launchctl", ["bootout", "gui/\(getuid())/com.ngotak.app"])
        do {
            if FileManager.default.fileExists(atPath: agentURL.path) {
                try FileManager.default.removeItem(at: agentURL)
            }
        } catch {
            print("Ngotak: launch-at-login: \(error)")
            return false
        }
        return true
    }

    @discardableResult
    private static func run(_ path: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return -1
        }
        process.waitUntilExit()
        return process.terminationStatus
    }
}
