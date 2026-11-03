import XCTest
@testable import HyperTray

final class HyperTrayTests: XCTestCase {
    func testScriptOutputTruncatesTextAndPreservesFields() throws {
        let output = try ScriptOutput.parse(Data(##"{"text":" 123456789012 ","icon":"globe","icon_color":"#abcdef"}"##.utf8))
        XCTAssertEqual(output.text, "1234567890")
        XCTAssertEqual(output.icon, "globe")
        XCTAssertEqual(output.iconColor, "#abcdef")
    }
    func testScriptOutputRejectsEmptyAndWrongTypes() {
        XCTAssertThrowsError(try ScriptOutput.parse(Data(#"{"text":"  "}"#.utf8)))
        XCTAssertThrowsError(try ScriptOutput.parse(Data(#"{"text":42}"#.utf8)))
    }
    func testAutomationRoundTrips() throws {
        var automation = Automation(kind: .sites)
        automation.sites = "https://example.com\nhttps://example.org"
        let decoded = try JSONDecoder().decode(Automation.self, from: JSONEncoder().encode(automation))
        XCTAssertEqual(decoded, automation)
    }
    func testProcessTimeoutAndOutput() throws {
        XCTAssertEqual(try runProcess("/bin/echo", ["hello"]).trimmingCharacters(in: .whitespacesAndNewlines), "hello")
        XCTAssertThrowsError(try runProcess("/bin/sleep", ["2"], timeout: 0.1))
    }
}
