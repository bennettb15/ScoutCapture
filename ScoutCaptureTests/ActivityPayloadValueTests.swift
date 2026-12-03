import XCTest
import Supabase
@testable import ScoutCapture

final class ActivityPayloadValueTests: XCTestCase {
    func testActivityPayloadReadsExistingSupabaseJSON() throws {
        let existing: [String: AnyJSON] = [
            "null": .null,
            "bool": .bool(true),
            "integer": .integer(3),
            "double": .double(2.5),
            "string": .string("saved"),
            "object": .object(["name": .string("Scout")]),
            "array": .array([.integer(1), .bool(false)])
        ]
        let encoded = try JSONEncoder().encode(existing)
        let decoded = try JSONDecoder().decode([String: ActivityPayloadValue].self, from: encoded)

        XCTAssertEqual(decoded["null"], .null)
        XCTAssertEqual(decoded["bool"], .bool(true))
        XCTAssertEqual(decoded["integer"], .integer(3))
        XCTAssertEqual(decoded["double"], .double(2.5))
        XCTAssertEqual(decoded["string"], .string("saved"))
        XCTAssertEqual(decoded["object"], .object(["name": .string("Scout")]))
        XCTAssertEqual(decoded["array"], .array([.integer(1), .bool(false)]))
    }

    func testNewActivityPayloadWritesSupabaseCompatibleJSON() throws {
        let payload: [String: ActivityPayloadValue] = [
            "client_event_id": .string("event"),
            "nested": .object(["count": .integer(2), "valid": .bool(true)])
        ]
        let encoded = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode([String: AnyJSON].self, from: encoded)

        XCTAssertEqual(decoded["client_event_id"], .string("event"))
        XCTAssertEqual(decoded["nested"], .object(["count": .integer(2), "valid": .bool(true)]))
    }
}
