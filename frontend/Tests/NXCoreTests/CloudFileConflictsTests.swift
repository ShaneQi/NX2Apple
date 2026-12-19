import XCTest
@testable import NXCore

/// The real conflict check on a file iCloud does not hold in conflict: nothing to ask, nothing to keep, and the file stays as it is.
final class CloudFileConflictsTests: XCTestCase {
    func testAFileWithoutConflictVersionsHasNoneAndKeepsNothing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CloudFileConflictsTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("save.dmsync")
        try Data("not a save".utf8).write(to: file)
        let conflicts = ICloudFileConflicts()
        XCTAssertEqual(conflicts.versions(of: file), [])
        var backedUp: [URL] = []
        XCTAssertEqual(conflicts.keep(CloudFileVersion.currentID, of: file) { backedUp.append($0) }, .changed)
        XCTAssertEqual(backedUp, [], "no conflict: no copy is backed up")
        XCTAssertEqual(try Data(contentsOf: file), Data("not a save".utf8))
    }

    func testAMissingFileHasNoVersions() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).dmsync")
        XCTAssertEqual(ICloudFileConflicts().versions(of: file), [])
    }
}
