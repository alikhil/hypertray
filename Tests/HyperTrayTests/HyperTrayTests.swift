import XCTest
@testable import HyperTray

final class HyperTrayTests: XCTestCase {
    func testScriptOutputTruncatesTextAndPreservesFields() throws {
        let output = try ScriptOutput.parse(Data(##"{"text":" 123456789012 ","icon":"globe","icon_color":"#abcdef"}"##.utf8))
        XCTAssertEqual(output.text, "1234567890")
        XCTAssertEqual(output.icon, "globe")
        XCTAssertEqual(output.iconColor, "#ABCDEF")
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
    func testUSBRegistryParsesOnlyDeviceNodesAndUsesStableIdentity() throws {
        let tree: [String: Any] = ["IOObjectClass": "Root", "USB Product Name": "Not a device", "IORegistryEntryChildren": [
            ["IOObjectClass": "IOUSBHostDevice", "USB Product Name": "Camera", "idVendor": 1133, "idProduct": 42, "USB Serial Number": "serial", "locationID": 123],
            ["IOObjectClass": "IOUSBDevice", "kUSBProductString": "Keyboard", "idVendor": 12, "idProduct": 34, "locationID": 456],
            ["IOObjectClass": "Other", "USB Product Name": "Ignored"]
        ]]
        let data = try PropertyListSerialization.data(fromPropertyList: tree, format: .xml, options: 0)
        XCTAssertEqual(try USBScanner.parse(data), [USBDevice(id: "0x046d|0x002a|serial", name: "Camera"), USBDevice(id: "0x000c|0x0022|456", name: "Keyboard")])
    }
    func testProcessReportsStderrOnFailureEvenWithStdout() throws {
        XCTAssertThrowsError(try runProcess("/bin/bash", ["-c", "echo partial; echo useful-error >&2; exit 3"])) { error in
            XCTAssertTrue(error.localizedDescription.contains("useful-error"))
        }
        XCTAssertEqual(try runProcess("/bin/bash", ["-c", "echo ok; exit 3"], allowNonzeroWithOutput: true).trimmingCharacters(in: .whitespacesAndNewlines), "ok")
    }

    func testLiveUSBScanWhenRequested() throws {
        guard ProcessInfo.processInfo.environment["HYPERTRAY_TEST_LIVE_USB"] == "1" else { throw XCTSkip("Live USB registry access is opt-in") }
        let devices = try USBScanner.scan()
        XCTAssertEqual(Set(devices.map(\.id)).count, devices.count)
    }
    func testOlderAutomationWithoutUSBSelectionStillDecodes() throws {
        let a = Automation(kind: .usb)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as? [String: Any])
        object.removeValue(forKey: "selectedDevices")
        let loaded = try JSONDecoder().decode(Automation.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(loaded.selectedDevices)
    }

    func testHistoryWindowsAvailabilityAndUnreachablePing() throws {
        let now = Date(timeIntervalSince1970: 100_000)
        var history = History()
        history.recordPing(host: "one", milliseconds: 5, at: now.addingTimeInterval(-901))
        history.recordPing(host: "one", milliseconds: nil, at: now.addingTimeInterval(-30))
        history.recordPing(host: "one", milliseconds: 10, at: now)
        history.recordPing(host: "two", milliseconds: 20, at: now)
        let samples = history.pingSamples(host: "one", at: now)
        XCTAssertEqual(samples.count, 2)
        XCTAssertNil(samples[0].milliseconds)
        XCTAssertEqual(samples[1].milliseconds, 10)
        history.recordSites([SiteCheck(url: "a", ok: false)], at: now.addingTimeInterval(-86401))
        history.recordSites([SiteCheck(url: "a", ok: false), SiteCheck(url: "b", ok: true)], at: now.addingTimeInterval(-60))
        history.recordSites([SiteCheck(url: "a", ok: true)], at: now)
        XCTAssertEqual(history.availability(url: "a", at: now), 50)
        XCTAssertEqual(history.availability(url: "b", at: now), 100)
        XCTAssertNil(history.availability(url: "missing", at: now))
    }

    func testBundledLucideLibraryIncludesOriginalNamesAndAliases() throws {
        XCTAssertGreaterThan(Lucide.names.count, 1800)
        XCTAssertNotNil(Lucide.image("webcam"))
        XCTAssertNotNil(Lucide.image("alarm-check"))
        XCTAssertNotNil(Lucide.image("bitcoin"))
        XCTAssertEqual(Lucide.canonical("cable.connector"), "usb")
    }

    func testOriginalScriptColorFormats() {
        XCTAssertEqual(normalizeScriptColor("#abc"), "#AABBCC")
        XCTAssertEqual(normalizeScriptColor("rgb(10, 20, 300)"), "#0A14FF")
        XCTAssertEqual(normalizeScriptColor("1,2,3"), "#010203")
        XCTAssertNil(normalizeScriptColor("not-a-color"))
    }

}
