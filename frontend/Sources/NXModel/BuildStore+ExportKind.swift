import Foundation

// The kind of IPA an export makes (the shared NX Launcher app, a single app or a game framework) is a choice on the Install card.
// Choosing another kind starts step 1 again, because the last export is not what the new choice makes. Choosing the first kind
// again shows its export done once more, as long as nothing was built since and its file is still there.

/// What one kind's finished export showed when another kind was chosen.
struct ParkedExport: Equatable {
    var exportedIPAPath: String
    var externalRomfsImagePath: String
    var completedOneGameSeparateRomfs: Bool
    var send: DataSend
    /// The build the export belongs to: any build, stop or failure since then makes it stale.
    var generation: Int
    var basePath: String
}

extension BuildStore {
    /// Moves from the export kind `old` to `new` ("shared", "one" or "framework"): parks `old`'s finished export and brings
    /// back `new`'s, or clears the export when `new` has none that is still valid.
    package func switchExportKind(from old: String, to new: String, fileManager fm: FileManager = .default) {
        guard old != new else { return }
        if !exportedIPAPath.isEmpty, !running {
            parkedExports[old] = ParkedExport(exportedIPAPath: exportedIPAPath,
                                              externalRomfsImagePath: externalRomfsImagePath,
                                              completedOneGameSeparateRomfs: completedOneGameSeparateRomfs,
                                              send: send,
                                              generation: archiveGeneration,
                                              basePath: basePath)
        } else {
            parkedExports[old] = nil
        }
        if !running, let parked = parkedExports.removeValue(forKey: new),
           parked.generation == archiveGeneration, parked.basePath == basePath,
           fm.fileExists(atPath: parked.exportedIPAPath) {
            exportedIPAPath = parked.exportedIPAPath
            externalRomfsImagePath = parked.externalRomfsImagePath
            completedOneGameSeparateRomfs = parked.completedOneGameSeparateRomfs
            send = parked.send
            return
        }
        exportedIPAPath = ""
        clearSeparateRomfsState(includeActiveBuild: false)
        send = .idle
    }
}
