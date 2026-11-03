import AppKit
import SwiftUI
import ApplicationServices

func runProcess(_ executable: String, _ arguments: [String], timeout: TimeInterval = 5, input: String? = nil) throws -> String {
    let process = Process(); process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
    let out = Pipe(); let err = Pipe(); process.standardOutput = out; process.standardError = err
    let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    FileManager.default.createFile(atPath: outputURL.path, contents: nil)
    let outputFile = try FileHandle(forWritingTo: outputURL)
    defer { try? outputFile.close(); try? FileManager.default.removeItem(at: outputURL) }
    // A file avoids blocking the child if it produces more than a pipe buffer.
    process.standardOutput = outputFile; process.standardError = FileHandle.nullDevice
    if let input { let pipe = Pipe(); process.standardInput = pipe; try process.run(); pipe.fileHandleForWriting.write(Data(input.utf8)); try? pipe.fileHandleForWriting.close() } else { try process.run() }
    let deadline = Date().addingTimeInterval(timeout)
    while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    if process.isRunning { process.terminate(); throw NSError(domain: "HyperTray", code: 2, userInfo: [NSLocalizedDescriptionKey: "Command timed out."]) }
    process.waitUntilExit(); try outputFile.synchronize()
    let data = try Data(contentsOf: outputURL)
    guard data.count < 1_048_576 else { throw NSError(domain: "HyperTray", code: 3, userInfo: [NSLocalizedDescriptionKey: "Command output is too large."]) }
    let text = String(decoding: data, as: UTF8.self)
    if process.terminationStatus != 0 && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw NSError(domain: "HyperTray", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "Command failed (exit \(process.terminationStatus))."]) }
    return text
}

enum Monitor {
    static func check(_ a: Automation) async -> ResultState {
        do {
            switch a.kind {
            case .script:
                guard !a.scriptPath.isEmpty else { throw error("Choose a script file.") }
                let result = try runProcess("/bin/bash", [a.scriptPath])
                let output = try ScriptOutput.parse(Data(result.utf8))
                return ResultState(text: output.text ?? "", detail: result.trimmingCharacters(in: .whitespacesAndNewlines), good: true, icon: output.icon, color: output.iconColor)
            case .ping:
                let host = a.host.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !host.isEmpty, host.range(of: "^[A-Za-z0-9.:_-]{1,253}$", options: .regularExpression) != nil, !host.hasPrefix("-") else { throw error("Enter a valid host name or IP address.") }
                let output = try runProcess("/sbin/ping", ["-c", "1", "-W", "2000", host], timeout: 4)
                let pattern = try NSRegularExpression(pattern: "time[=<]([0-9.]+)\\s*ms")
                guard let match = pattern.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)), let range = Range(match.range(at: 1), in: output), let ms = Double(output[range]) else { throw error("Host did not respond.") }
                return ResultState(text: a.thresholdMode ? "" : String(format: "%.0f ms", ms), detail: String(format: "%@ · %.1f ms", host, ms), good: !a.thresholdMode || ms <= a.threshold)
            case .sites:
                let entries = a.sites.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.prefix(6)
                guard !entries.isEmpty else { throw error("Add at least one URL.") }
                var details: [String] = []; var up = 0
                for entry in entries {
                    let value = entry.contains("://") ? entry : "https://" + entry
                    guard let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { details.append("\(entry): invalid URL"); continue }
                    do { var request = URLRequest(url: url); request.timeoutInterval = 5; let (_, response) = try await URLSession.shared.data(for: request); let code = (response as? HTTPURLResponse)?.statusCode ?? 0; let ok = (200..<400).contains(code); if ok { up += 1 }; details.append("\(entry): \(code)") } catch { details.append("\(entry): unavailable") }
                }
                return ResultState(text: "\(up)/\(entries.count)", detail: details.joined(separator: "\n"), good: up == entries.count)
            case .usb:
                let output = try runProcess("/usr/sbin/ioreg", ["-p", "IOUSB", "-l", "-w", "0"], timeout: 10)
                let names = a.devices.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard !names.isEmpty else { throw error("Enter USB device names, one per line.") }
                let matched = names.filter { output.localizedCaseInsensitiveContains($0) }
                return ResultState(text: "\(matched.count)/\(names.count)", detail: names.map { "\($0): \(matched.contains($0) ? "connected" : "not found")" }.joined(separator: "\n"), good: matched.count == names.count)
            case .notifications:
                guard AXIsProcessTrusted() else { throw error("Enable Accessibility access in System Settings to read Dock badges.") }
                guard !a.appName.isEmpty else { throw error("Enter a Dock app name.") }
                let script = """
                tell application "System Events" to tell process "Dock"
                  set rows to ""
                  repeat with tile in (UI elements of list 1)
                    try
                      set n to name of tile as string
                      set b to ""
                      try
                        set b to value of attribute "AXStatusLabel" of tile as string
                      end try
                      set rows to rows & n & tab & b & linefeed
                    end try
                  end repeat
                  return rows
                end tell
                """
                let output = try runProcess("/usr/bin/osascript", ["-e", script])
                guard let row = output.components(separatedBy: .newlines).first(where: { $0.components(separatedBy: "\t").first?.caseInsensitiveCompare(a.appName) == .orderedSame }) else { throw error("App not found in the Dock.") }
                let badge = row.components(separatedBy: "\t").dropFirst().first ?? ""
                return ResultState(text: a.badgeCounter ? badge : "", detail: badge.isEmpty ? "No badge" : "Badge: \(badge)", good: !badge.isEmpty)
            }
        } catch { return ResultState(detail: error.localizedDescription) }
    }
    static func error(_ message: String) -> NSError { NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
}
