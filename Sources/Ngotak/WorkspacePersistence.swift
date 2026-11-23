import Foundation

/// On-disk envelope. `version` lets future releases migrate without guessing
/// whether a field is absent or intentionally empty.
struct WorkspaceFile: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var profiles: [WorkspaceProfile]
    var launchMissingApps: Bool

    init(version: Int = WorkspaceFile.currentVersion,
         profiles: [WorkspaceProfile] = [],
         launchMissingApps: Bool = false) {
        self.version = version
        self.profiles = profiles
        self.launchMissingApps = launchMissingApps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = max(0, try c.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion)
        if version > Self.currentVersion {
            throw DecodingError.dataCorruptedError(
                forKey: .version, in: c,
                debugDescription: "workspaces.json version \(version) is newer than \(Self.currentVersion)")
        }
        // A present-but-invalid list is corruption, not an empty file. Losing a
        // profile here used to be silent and the next save wrote the empty list.
        profiles = try c.decode([WorkspaceProfile].self, forKey: .profiles)
        launchMissingApps = try c.decodeIfPresent(Bool.self, forKey: .launchMissingApps) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case version, profiles, launchMissingApps
    }
}

/// Versioned persistence with legacy-array migration and corrupt-file
/// quarantine. `baseDirectory` is injectable so tests never touch the real
/// Application Support folder.
final class WorkspacePersistence {
    let fileURL: URL
    /// Set when a corrupt file could not be moved aside. Refusing writes keeps
    /// that file recoverable instead of overwriting it with an empty profile list.
    private(set) var readOnly = false

    init(baseDirectory: URL? = nil) {
        let base = baseDirectory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Ngotak", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        fileURL = base.appendingPathComponent("workspaces.json")
    }

    var fileExists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    func load() -> WorkspaceFile {
        guard fileExists else { return WorkspaceFile() }
        do {
            return try decode(Data(contentsOf: fileURL))
        } catch {
            // Keep the unreadable file for recovery rather than overwriting it.
            let backup = fileURL.appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970))")
            do {
                try FileManager.default.moveItem(at: fileURL, to: backup)
                print("Ngotak: workspaces.json was unreadable; moved to \(backup.lastPathComponent)")
            } catch {
                readOnly = true
                print("Ngotak: workspaces.json was unreadable and could not be preserved; saving disabled")
            }
            return WorkspaceFile()
        }
    }

    func save(_ file: WorkspaceFile) throws {
        guard !readOnly else { throw WorkspacePersistenceError.readOnlyRecovery }
        try encode(file).write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: fileURL.path)
    }

    func encode(_ file: WorkspaceFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }

    /// Current envelope or the pre-versioning bare array.
    func decode(_ data: Data) throws -> WorkspaceFile {
        if let file = try? JSONDecoder().decode(WorkspaceFile.self, from: data) {
            return file
        }
        let legacy = try JSONDecoder().decode([WorkspaceProfile].self, from: data)
        return WorkspaceFile(version: 0, profiles: legacy)
    }
}

enum WorkspacePersistenceError: LocalizedError {
    case readOnlyRecovery

    var errorDescription: String? {
        switch self {
        case .readOnlyRecovery:
            return "The existing workspaces file could not be preserved, so Ngotak is not overwriting it."
        }
    }
}
