import Foundation

/// iCloud Drive keeps both copies when two devices wrote the same cloud save before either synced: the file shows one of them, the
/// others wait as unresolved conflict versions (NSFileVersion). The check before a launch reads them once the file is on this device,
/// asks the player which one to keep, and resolves the conflict with that one, so a game never starts on a save that iCloud may still
/// swap for another. The Mac launcher's `NXCore/CloudFileConflicts.swift` does the same.
public struct CloudFileVersion: Equatable, Identifiable, Sendable {
    /// `CloudFileVersion.currentID` for the copy the file shows now, the version's own file path for a conflict version.
    public var id: String
    public var isCurrent: Bool
    /// The device that wrote it, as iCloud names it. nil when iCloud does not say.
    public var device: String?
    public var modified: Date?
    public var bytes: Int64?
    /// The save the copy holds (`save.dmsync` header): its own save time and device model. nil when it does not read as a save.
    public var save: CloudSaveSyncCheck.Save?

    public static let currentID = "current"

    public init(id: String, isCurrent: Bool, device: String?, modified: Date?, bytes: Int64?, save: CloudSaveSyncCheck.Save?) {
        self.id = id
        self.isCurrent = isCurrent
        self.device = device
        self.modified = modified
        self.bytes = bytes
        self.save = save
    }
}

/// What came of keeping one version.
public enum CloudFileConflictResolution: Equatable, Sendable {
    case resolved
    /// The versions changed since they were read (iCloud resolved them, or a new one came): nothing was touched, read them again.
    case changed
    case failed(String)
}

public protocol CloudFileConflictChecking: Sendable {
    /// The file's versions when iCloud holds it in conflict, the current copy first. Empty: no conflict. Not on the main thread.
    func versions(of file: URL) -> [CloudFileVersion]
    /// Keeps the version `id` (from `versions(of:)`) as the file: each version that is not kept goes to `backup` first (its own
    /// file), then the chosen one replaces the file, the conflict is marked resolved and the other versions are removed. Not on the
    /// main thread.
    func keep(_ id: String, of file: URL, backup: (URL) throws -> Void) -> CloudFileConflictResolution
}

/// The real one, through NSFileVersion and a coordinated write.
public struct ICloudFileConflicts: CloudFileConflictChecking {
    public init() {}

    public func versions(of file: URL) -> [CloudFileVersion] {
        guard let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: file), !conflicts.isEmpty else { return [] }
        var list: [CloudFileVersion] = []
        let current = NSFileVersion.currentVersionOfItem(at: file)
        list.append(Self.describe(file, id: CloudFileVersion.currentID, isCurrent: true,
                                  device: current?.localizedNameOfSavingComputer, modified: current?.modificationDate))
        for version in conflicts {
            list.append(Self.describe(version.url, id: version.url.path, isCurrent: false,
                                      device: version.localizedNameOfSavingComputer, modified: version.modificationDate))
        }
        return list
    }

    public func keep(_ id: String, of file: URL, backup: (URL) throws -> Void) -> CloudFileConflictResolution {
        guard let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: file), !conflicts.isEmpty else { return .changed }
        var chosen: NSFileVersion?
        if id != CloudFileVersion.currentID {
            guard let match = conflicts.first(where: { $0.url.path == id }) else { return .changed }
            chosen = match
        }
        do {
            // Every copy that is not kept stays in this device's backups, so no save is lost by a wrong pick
            if chosen != nil { try backup(file) }
            for version in conflicts where version !== chosen { try backup(version.url) }
        } catch {
            return .failed(error.localizedDescription)
        }
        var coordination: NSError?
        var failure: String?
        NSFileCoordinator().coordinate(writingItemAt: file, options: chosen == nil ? [] : .forReplacing, error: &coordination) { url in
            do {
                if let chosen { _ = try chosen.replaceItem(at: url, options: []) }
                for version in conflicts { version.isResolved = true }
                try NSFileVersion.removeOtherVersionsOfItem(at: url)
            } catch {
                failure = error.localizedDescription
            }
        }
        if let coordination { return .failed(coordination.localizedDescription) }
        if let failure { return .failed(failure) }
        return .resolved
    }

    private static func describe(_ url: URL, id: String, isCurrent: Bool, device: String?, modified: Date?) -> CloudFileVersion {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) }
        let name = device?.trimmingCharacters(in: .whitespacesAndNewlines)
        return CloudFileVersion(id: id, isCurrent: isCurrent, device: name?.isEmpty == false ? name : nil, modified: modified,
                                bytes: bytes, save: CloudSaveSyncCheck.readArchive(at: url, into: nil))
    }
}

extension CloudSaveSyncCheck {
    /// Keeps a copy of the cloud save that the player did not pick as a "cloud" backup in `save-backups/`, unpacked like the one
    /// `applyChoice(.local)` keeps, so Restore backup can bring it back. A copy that does not read as a save is kept as its file.
    static func backupCloudVersion(at file: URL, in appFolder: URL, slot: Int = 1, now: Date,
                                   fileManager fm: FileManager = .default) throws {
        let save = saveURL(in: appFolder, slot: slot)
        let staging = appFolder.appendingPathComponent("\(save.lastPathComponent).version-stage-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        let backupDir = try makeBackupDirectory(in: appFolder, slot: slot, side: "cloud", now: now, fileManager: fm)
        do {
            if readArchive(at: file, into: staging, fileManager: fm) != nil {
                for folder in saveFolders {
                    let src = staging.appendingPathComponent(folder, isDirectory: true)
                    if fm.fileExists(atPath: src.path) {
                        try fm.moveItem(at: src, to: backupDir.appendingPathComponent(folder, isDirectory: true))
                    }
                }
            } else {
                try fm.copyItem(at: file, to: backupDir.appendingPathComponent("save.dmsync", isDirectory: false))
            }
        } catch {
            try? fm.removeItem(at: backupDir)
            throw error
        }
    }
}
