import XCTest
@testable import Maltex

final class TrackerServiceTests: XCTestCase {

    func testIsValidTrackerSourceURLRejectsWhitespaceMissingHostAndUnsupportedSchemes() {
        XCTAssertTrue(TrackerService.isValidTrackerSourceURL("https://cf.trackerslist.com/best.txt"))
        XCTAssertTrue(TrackerService.isValidTrackerSourceURL("  http://example.com/trackers.txt  "))

        // macOS 14+ URL(string:) percent-encodes spaces by default; guard against internal whitespace.
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("https://example.com/my list.txt"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("https://"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("http://"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("udp://tracker.opentrackr.org:1337/announce"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("javascript:alert(1)"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL(""))
    }

    func testMergeTrackersDeduplicatesPreservingOrder() {
        let merged = TrackerService.mergeTrackers([
            "  udp://a.example:6969/announce\n\nhttps://b.example/announce  ",
            "https://b.example/announce\nhttp://c.example/announce\n",
        ])
        XCTAssertEqual(merged, [
            "udp://a.example:6969/announce",
            "https://b.example/announce",
            "http://c.example/announce",
        ])
    }
}
