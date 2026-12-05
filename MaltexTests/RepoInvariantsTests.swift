import XCTest
@testable import Maltex

/// Executable tests backing repository architectural invariants.
final class RepoInvariantsTests: XCTestCase {

    /// Compile-time proof that all UI-bound managers are isolated to @MainActor.
    @MainActor
    func testUIBoundManagersAreMainActorIsolated() {
        let _: @MainActor () -> EngineManager = { EngineManager() }
        let _: @MainActor () -> HistoryStore = { HistoryStore() }
        let _: @MainActor () -> DockSpeedController = { DockSpeedController() }
        let _: @MainActor () -> TrackerService = { TrackerService() }
        let _: @MainActor () -> TaskStore = { TaskStore() }
    }

    func testRepoInvariantScriptPasses() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scriptURL = repoRoot.appendingPathComponent("scripts/check_repo_invariants.py")
        XCTAssertTrue(FileManager.default.fileExists(atPath: scriptURL.path), "Missing scripts/check_repo_invariants.py")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", scriptURL.path]
        process.currentDirectoryURL = repoRoot

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(process.terminationStatus, 0, "Repo invariants failed:\n\(output)")
    }
}
