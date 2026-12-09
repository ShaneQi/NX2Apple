import XCTest
@testable import NX2Apple
@testable import NXCore
@testable import NXModel

/// Choosing another kind of IPA on the Install card and then the first kind again shows the first kind's export done once more
/// (BuildStore+ExportKind.swift), as long as nothing was built since and its file is still there.
@MainActor final class ExportKindSwitchTests: IsolatedDefaultsTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("export-kind-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        try super.tearDownWithError()
    }

    private func frameworkExport() throws -> (BuildStore, String) {
        let build = LauncherStores(defaults: testDefaults).build
        let framework = folder.appendingPathComponent("DmGame0100000000000000.framework").path
        try FileManager.default.createDirectory(atPath: framework, withIntermediateDirectories: true)
        build.exportedIPAPath = framework
        build.done = true
        return (build, framework)
    }

    func testSwitchingAwayAndBackKeepsTheFrameworkExport() throws {
        let (build, framework) = try frameworkExport()
        build.switchExportKind(from: "framework", to: "shared")
        XCTAssertEqual(build.exportedIPAPath, "")
        build.switchExportKind(from: "shared", to: "framework")
        XCTAssertEqual(build.exportedIPAPath, framework)
        XCTAssertTrue(build.completedFramework)
        XCTAssertEqual(build.completionStatus, .exported)
    }

    func testEachKindKeepsItsOwnExport() throws {
        let (build, framework) = try frameworkExport()
        build.switchExportKind(from: "framework", to: "shared")
        let ipa = folder.appendingPathComponent("NX2Apple.ipa").path
        FileManager.default.createFile(atPath: ipa, contents: Data([1]))
        build.exportedIPAPath = ipa
        build.send = .sent(app: "org.nxnative.shell")
        build.switchExportKind(from: "shared", to: "framework")
        XCTAssertEqual(build.exportedIPAPath, framework)
        XCTAssertEqual(build.send, .idle)
        build.switchExportKind(from: "framework", to: "shared")
        XCTAssertEqual(build.exportedIPAPath, ipa)
        XCTAssertEqual(build.send, .sent(app: "org.nxnative.shell"))
    }

    func testAnExportIsNotBroughtBackAfterAnotherBuildOrWhenItsFileIsGone() throws {
        let (build, framework) = try frameworkExport()
        build.switchExportKind(from: "framework", to: "one")
        build.archiveGeneration &+= 1   // a build, stop or failure since
        build.switchExportKind(from: "one", to: "framework")
        XCTAssertEqual(build.exportedIPAPath, "")

        build.exportedIPAPath = framework
        build.switchExportKind(from: "framework", to: "one")
        try FileManager.default.removeItem(atPath: framework)
        build.switchExportKind(from: "one", to: "framework")
        XCTAssertEqual(build.exportedIPAPath, "")
    }
}
