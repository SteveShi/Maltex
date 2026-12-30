import XCTest
@testable import Maltex

final class TaskPresentationTests: XCTestCase {

    // MARK: - Helpers

    private func makeTask(
        gid: String,
        status: DownloadTask.TaskStatus = .active,
        totalLength: Int64 = 1_000,
        completedLength: Int64 = 500,
        downloadSpeed: Int64 = 0,
        uploadSpeed: Int64 = 0,
        seeder: Bool = false,
        dir: String = "/tmp/downloads",
        filePath: String = "/tmp/downloads/sample.iso",
        btName: String? = nil,
        completedDate: Date? = nil
    ) throws -> DownloadTask {
        let btJSON: String
        if let btName {
            btJSON = """
            , "bittorrent": { "info": { "name": "\(btName)" } }
            """
        } else {
            btJSON = ""
        }

        let json = """
        {
            "gid": "\(gid)",
            "status": "\(status.rawValue)",
            "totalLength": "\(totalLength)",
            "completedLength": "\(completedLength)",
            "uploadLength": "0",
            "downloadSpeed": "\(downloadSpeed)",
            "uploadSpeed": "\(uploadSpeed)",
            "connections": "4",
            "seeder": "\(seeder ? "true" : "false")",
            "dir": "\(dir)",
            "files": [{
                "index": "1",
                "path": "\(filePath)",
                "length": "\(totalLength)",
                "completedLength": "\(completedLength)",
                "selected": "true",
                "uris": []
            }]\(btJSON)
        }
        """.data(using: .utf8)!

        var task = try JSONDecoder().decode(DownloadTask.self, from: json)
        task.completedDate = completedDate
        return task
    }

    // MARK: - Progress Clamping

    func testProgressFractionClampsZeroAndOverflow() throws {
        let zeroIncomplete = try makeTask(gid: "z1", status: .active, totalLength: 0, completedLength: 0)
        XCTAssertEqual(zeroIncomplete.progressFraction, 0.0, accuracy: 0.0001)
        XCTAssertEqual(zeroIncomplete.progressPercentageText, "0%")

        let zeroComplete = try makeTask(gid: "z2", status: .complete, totalLength: 0, completedLength: 0)
        XCTAssertEqual(zeroComplete.progressFraction, 1.0, accuracy: 0.0001)
        XCTAssertEqual(zeroComplete.progressPercentageText, "100%")

        let overflow = try makeTask(gid: "ov", status: .active, totalLength: 100, completedLength: 150)
        XCTAssertEqual(overflow.progressFraction, 1.0, accuracy: 0.0001)
        XCTAssertEqual(overflow.progressPercentageText, "100%")

        let partial = try makeTask(gid: "pt", status: .active, totalLength: 1000, completedLength: 640)
        XCTAssertEqual(partial.progressFraction, 0.64, accuracy: 0.0001)
        XCTAssertEqual(partial.progressPercentageText, "64%")
    }

    // MARK: - TaskFilter Matching, Counting & Search

    func testTaskFilterCategoriesAndSeedingClassification() throws {
        let downloading = try makeTask(gid: "d1", status: .active, totalLength: 1000, completedLength: 400, downloadSpeed: 2048)
        let seeding = try makeTask(gid: "s1", status: .active, totalLength: 1000, completedLength: 1000, uploadSpeed: 4096, seeder: true, btName: "Ubuntu ISO")
        let waiting = try makeTask(gid: "w1", status: .waiting)
        let paused = try makeTask(gid: "p1", status: .paused)
        let errored = try makeTask(gid: "e1", status: .error)
        let completedOld = try makeTask(gid: "c1", status: .complete, totalLength: 1000, completedLength: 1000, completedDate: Date(timeIntervalSince1970: 100))
        let completedNew = try makeTask(gid: "c2", status: .complete, totalLength: 1000, completedLength: 1000, completedDate: Date(timeIntervalSince1970: 200))

        let all = [downloading, seeding, waiting, paused, errored, completedOld, completedNew]

        XCTAssertEqual(TaskFilter.all.count(in: all), 7)
        XCTAssertEqual(TaskFilter.downloading.filter(all).map(\.gid), ["d1"])
        XCTAssertEqual(TaskFilter.uploading.filter(all).map(\.gid), ["s1"])
        XCTAssertEqual(TaskFilter.waiting.filter(all).map(\.gid), ["w1"])
        XCTAssertEqual(TaskFilter.paused.filter(all).map(\.gid), ["p1"])
        XCTAssertEqual(TaskFilter.stopped.filter(all).map(\.gid), ["e1"])
        // Completed includes seeding + complete sorted newest first
        XCTAssertEqual(TaskFilter.completed.filter(all).map(\.gid), ["c2", "c1", "s1"])
    }

    func testTaskFilterSearchMatchesNameAndDirectoryCaseInsensitively() throws {
        let ubuntu = try makeTask(gid: "u1", status: .active, dir: "/Users/test/ISOs", filePath: "/Users/test/ISOs/ubuntu-24.04.iso")
        let archive = try makeTask(gid: "a1", status: .complete, dir: "/Users/test/Backups", filePath: "/Users/test/Backups/archive.tar.gz")
        let tasks = [ubuntu, archive]

        XCTAssertEqual(TaskFilter.all.filter(tasks, searchText: "UBUNTU").map(\.gid), ["u1"])
        XCTAssertEqual(TaskFilter.all.filter(tasks, searchText: "backups").map(\.gid), ["a1"])
        XCTAssertTrue(TaskFilter.downloading.filter(tasks, searchText: "archive").isEmpty)
        XCTAssertEqual(TaskFilter.all.filter(tasks, searchText: "archive").count, 1)
    }

    // MARK: - Reveal in Finder URL Resolution

    func testRevealURLPrefersExistingFileThenDirectoryThenNil() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maltex-reveal-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let existingFile = tempDir.appendingPathComponent("downloaded.bin")
        FileManager.default.createFile(atPath: existingFile.path, contents: Data("ok".utf8))

        let taskWithFile = try makeTask(gid: "f1", dir: tempDir.path, filePath: existingFile.path)
        XCTAssertEqual(taskWithFile.revealURL(), existingFile)

        let missingFile = tempDir.appendingPathComponent("not-created-yet.bin")
        let taskWithDirOnly = try makeTask(gid: "f2", dir: tempDir.path, filePath: missingFile.path)
        XCTAssertEqual(taskWithDirOnly.revealURL(), tempDir)

        let missingDir = "/nonexistent-maltex-path-\(UUID().uuidString)"
        let taskMissingAll = try makeTask(gid: "f3", dir: missingDir, filePath: "\(missingDir)/none.bin")
        XCTAssertNil(taskMissingAll.revealURL())
    }

    // MARK: - TaskStore Aggregate Upload Speed

    @MainActor
    func testTaskStoreTotalUploadSpeedAggregatesActiveAndSeedingTasks() throws {
        let store = TaskStore()
        let downloading = try makeTask(gid: "u1", status: .active, downloadSpeed: 5000, uploadSpeed: 1000)
        let seeding = try makeTask(gid: "u2", status: .active, totalLength: 100, completedLength: 100, uploadSpeed: 3000, seeder: true, btName: "Seed")
        let paused = try makeTask(gid: "u3", status: .paused, uploadSpeed: 9999)

        store.tasks = [downloading, seeding, paused]

        XCTAssertEqual(store.totalDownloadSpeed, 5000)
        XCTAssertEqual(store.totalUploadSpeed, 4000)
    }

    func testMediaTaskDecodingProgressAndSummary() throws {
        let vodJSON = """
        {
            "gid": "m1",
            "status": "active",
            "totalLength": "0",
            "completedLength": "0",
            "uploadLength": "0",
            "downloadSpeed": "524288",
            "uploadSpeed": "0",
            "connections": "4",
            "seeder": "false",
            "dir": "/tmp/downloads",
            "files": [{
                "index": "1",
                "path": "/tmp/downloads/video.mp4",
                "length": "0",
                "completedLength": "0",
                "selected": "true",
                "uris": []
            }],
            "media": {
                "state": "downloading",
                "protocol": "hls",
                "live": "false",
                "duration": "60000",
                "completedDuration": "20000",
                "downloadedLength": "4194304",
                "progress": "0.333333",
                "lengthKnown": "false",
                "error": "",
                "errorCode": ""
            }
        }
        """.data(using: .utf8)!

        let vodTask = try JSONDecoder().decode(DownloadTask.self, from: vodJSON)
        XCTAssertEqual(vodTask.protocolBadgeText, "HLS")
        XCTAssertFalse(vodTask.isLiveMedia)
        XCTAssertFalse(vodTask.canFinishLiveMedia)
        XCTAssertEqual(vodTask.progressFraction, 0.333333, accuracy: 0.0001)
        XCTAssertEqual(vodTask.progressPercentageText, "33%")
        XCTAssertNotNil(vodTask.mediaProgressSummary)

        let liveJSON = """
        {
            "gid": "m2",
            "status": "active",
            "totalLength": "0",
            "completedLength": "0",
            "uploadLength": "0",
            "downloadSpeed": "262144",
            "uploadSpeed": "0",
            "connections": "2",
            "seeder": "false",
            "dir": "/tmp/downloads",
            "files": [{
                "index": "1",
                "path": "/tmp/downloads/live.mp4",
                "length": "0",
                "completedLength": "0",
                "selected": "true",
                "uris": []
            }],
            "media": {
                "state": "downloading",
                "protocol": "dash",
                "live": "true",
                "completedDuration": "45000",
                "downloadedLength": "2097152",
                "lengthKnown": "false"
            }
        }
        """.data(using: .utf8)!

        let liveTask = try JSONDecoder().decode(DownloadTask.self, from: liveJSON)
        XCTAssertEqual(liveTask.protocolBadgeText, "DASH")
        XCTAssertTrue(liveTask.isLiveMedia)
        XCTAssertTrue(liveTask.canFinishLiveMedia)
        XCTAssertEqual(liveTask.progressFraction, 0.0, accuracy: 0.0001)
        XCTAssertEqual(liveTask.progressPercentageText, String(localized: "直播"))
        XCTAssertNotNil(liveTask.mediaProgressSummary)
    }

    func testBitTorrentV3FieldsAndFilePriorityDecoding() throws {
        let btJSON = """
        {
            "gid": "bt1",
            "status": "paused",
            "totalLength": "1048576",
            "completedLength": "0",
            "uploadLength": "0",
            "downloadSpeed": "0",
            "uploadSpeed": "0",
            "infoHash": "0123456789abcdef0123456789abcdef01234567",
            "connections": "0",
            "seeder": "false",
            "dir": "/tmp/downloads",
            "files": [
                {
                    "index": "1",
                    "path": "/tmp/downloads/a.bin",
                    "length": "524288",
                    "completedLength": "0",
                    "selected": "true",
                    "priority": "top",
                    "uris": []
                },
                {
                    "index": "2",
                    "path": "/tmp/downloads/b.bin",
                    "length": "524288",
                    "completedLength": "0",
                    "selected": "false",
                    "priority": "off",
                    "uris": []
                }
            ],
            "bittorrent": {
                "info": { "name": "Hybrid Torrent" },
                "fileSelectionState": "awaiting",
                "infoHashV1": "0123456789abcdef0123456789abcdef01234567",
                "infoHashV2": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
                "privateTorrent": "true",
                "state": "paused"
            }
        }
        """.data(using: .utf8)!

        let task = try JSONDecoder().decode(DownloadTask.self, from: btJSON)
        XCTAssertEqual(task.bittorrent?.fileSelectionState, "awaiting")
        XCTAssertEqual(task.bittorrent?.privateTorrent, true)
        XCTAssertEqual(task.bittorrent?.infoHashV2?.count, 64)
        XCTAssertEqual(task.files[0].priority, .top)
        XCTAssertEqual(task.files[1].priority, .off)
        XCTAssertTrue(task.canMoveDownload)
    }
}
