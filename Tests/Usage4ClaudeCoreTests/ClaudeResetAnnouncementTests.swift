import XCTest
@testable import Usage4ClaudeCore

final class ClaudeResetAnnouncementTests: XCTestCase {
    private let deadline = ISO8601DateFormatter().date(from: "2026-12-25T07:59:00Z")!
    private let open = #"{"reset_type":"banked","usable_until":"2026-12-25T07:59:00.000Z","text":"Use\n  it"}"#

    private func decode(_ reset: String, offset: TimeInterval = -1) throws -> ClaudeResetAnnouncement? {
        let json = #"{"data":{"latest_reset":\#(reset)}}"#
        return try ClaudeResetAnnouncement.decode(Data(json.utf8), now: deadline.addingTimeInterval(offset))
    }

    func testOpenAndCachedExpiry() throws {
        let offer = try XCTUnwrap(decode(open))
        XCTAssertEqual(offer.summary, "Use it")
        XCTAssertTrue(offer.isActive(at: deadline.addingTimeInterval(-1)))
        XCTAssertFalse(offer.isActive(at: deadline))
    }

    func testDeadlineAndExpired() throws {
        XCTAssertNil(try decode(open, offset: 0))
        XCTAssertNil(try decode(open, offset: 1))
    }

    func testFullAndNull() throws {
        XCTAssertNil(try decode(open.replacingOccurrences(of: "banked", with: "full")))
        XCTAssertNil(try decode("null"))
        XCTAssertNil(try decode(#"{"reset_type":"banked","usable_until":null}"#))
        XCTAssertEqual(try decode(#"{"reset_type":"banked","usable_until":"2026-12-25T07:59:00Z","text":null}"#)?.summary, "")
    }

    func testMalformed() throws {
        XCTAssertNil(try decode(#"{"reset_type":"banked","usable_until":"invalid"}"#))
        XCTAssertThrowsError(try decode("[]"))
        XCTAssertThrowsError(try decode("{"))
    }
}
