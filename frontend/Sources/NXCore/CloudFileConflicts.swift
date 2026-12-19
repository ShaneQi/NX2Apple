import Foundation

/// iCloud Drive keeps both copies when two devices wrote the same cloud save before either synced: the file shows one of them, the
/// others wait as unresolved conflict versions (NSFileVersion). The check before a start reads them once the file is on this Mac,
/// asks the player which one to keep, and resolves the conflict with that one, so the game never starts on a save that iCloud may
/// still swap for another.
package struct CloudFileVersion: Equatable, Identifiable, Sendable {
    /// `CloudFileVersion.currentID` for the copy the file shows now, the version's own file path for a conflict version.
    package var id: String
    package var isCurrent: Bool
    /// The device that wrote it, as iCloud names it ("Shane’s iPhone"). nil when iCloud does not say.
    package var device: String?
    package var modified: Date?
    package var bytes: Int64?
    /// The save the copy holds (`save.dmsync` header): its own save time and device model. nil when it does not read as a save.
    package var save: CloudSaveCheck.Save?

    package static let currentID = "current"

    package init(id: String, isCurrent: Bool, device: String?, modified: Date?, bytes: Int64?, save: CloudSaveCheck.Save?) {
        self.id = id
        self.isCurrent = isCurrent
        self.device = device
        self.modified = modified
        self.bytes = bytes
        self.save = save
    }
}

/// What came of keeping one version.
package enum CloudFileConflictResolution: Equatable, Sendable {
    case resolved
    /// The versions changed since they were read (iCloud resolved them, or a new one came): nothing was touched, read them again.
    case changed
    case failed(String)
}

package protocol CloudFileConflictChecking: Sendable {
    /// The file's versions when iCloud holds it in conflict, the current copy first. Empty: no conflict. Not on the main thread.
    func versions(of file: URL) -> [CloudFileVersion]
    /// Keeps the version `id` (from `versions(of:)`) as the file: each version that is not kept goes to `backup` first (its own
    /// file), then the chosen one replaces the file, the conflict is marked resolved and the other versions are removed. Not on the
    /// main thread.
    func keep(_ id: String, of file: URL, backup: (URL) throws -> Void) -> CloudFileConflictResolution
}

/// The real one, through NSFileVersion and a coordinated write.
package struct ICloudFileConflicts: CloudFileConflictChecking {
    package init() {}

    package func versions(of file: URL) -> [CloudFileVersion] {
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

    package func keep(_ id: String, of file: URL, backup: (URL) throws -> Void) -> CloudFileConflictResolution {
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
                                bytes: bytes, save: CloudSaveCheck.cloudSave(file: url))
    }
}
