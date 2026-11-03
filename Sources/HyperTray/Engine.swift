import AppKit
import SwiftUI
import ApplicationServices
import Darwin

func runProcess(_ executable: String, _ arguments: [String], timeout: TimeInterval = 5, input: String? = nil, maxOutput: Int = 1_048_576, allowNonzeroWithOutput: Bool = false, shouldCancel: () -> Bool = { false }) throws -> String {
    let process = Process(); process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
    let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    FileManager.default.createFile(atPath: outputURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
    let errorURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    FileManager.default.createFile(atPath: errorURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
    let outputFile = try FileHandle(forWritingTo: outputURL)
    let errorFile = try FileHandle(forWritingTo: errorURL)
    defer { try? outputFile.close(); try? errorFile.close(); try? FileManager.default.removeItem(at: outputURL); try? FileManager.default.removeItem(at: errorURL) }
    // A file avoids blocking the child if it produces more than a pipe buffer.
    process.standardOutput = outputFile; process.standardError = errorFile
    let inputURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var inputFile: FileHandle?
    defer { try? inputFile?.close(); try? FileManager.default.removeItem(at: inputURL) }
    if let input {
        guard FileManager.default.createFile(atPath: inputURL.path, contents: Data(input.utf8), attributes: [.posixPermissions: 0o600]) else {
            throw NSError(domain: "HyperTray", code: 4, userInfo: [NSLocalizedDescriptionKey: "Could not prepare command input."])
        }
        inputFile = try FileHandle(forReadingFrom: inputURL)
        process.standardInput = inputFile
    }
    try process.run()
    let deadline = Date().addingTimeInterval(timeout)
    while process.isRunning && Date() < deadline && !shouldCancel() { Thread.sleep(forTimeInterval: 0.05) }
    if process.isRunning {
        let cancelled = shouldCancel()
        _ = Darwin.kill(process.processIdentifier, SIGKILL)
        process.waitUntilExit()
        if cancelled { throw CancellationError() }
        throw NSError(domain: "HyperTray", code: 2, userInfo: [NSLocalizedDescriptionKey: "Command timed out."])
    }
    process.waitUntilExit(); try outputFile.synchronize()
    let data = try Data(contentsOf: outputURL)
    guard data.count <= maxOutput else { throw NSError(domain: "HyperTray", code: 3, userInfo: [NSLocalizedDescriptionKey: "Command output is too large."]) }
    let text = String(decoding: data, as: UTF8.self)
    if process.terminationStatus != 0 && !(allowNonzeroWithOutput && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
        try? errorFile.synchronize()
        let errorData = (try? Data(contentsOf: errorURL)) ?? Data()
        let lines = String(decoding: errorData.suffix(2048), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let description = lines.isEmpty ? "Command failed (exit \(process.terminationStatus))." : "Command failed (exit \(process.terminationStatus)): \(lines)"
        throw NSError(domain: "HyperTray", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: description])
    }
    return text
}

enum Monitor {
    static func check(_ a: Automation) async -> ResultState {
        do {
            switch a.kind {
            case .script:
                guard !a.scriptPath.isEmpty else { return ResultState(detail: "Set a script path to start", summary: "No script selected") }
                let result: String
                do { result = try runProcess("/bin/bash", [a.scriptPath], allowNonzeroWithOutput: true, shouldCancel: { Task.isCancelled }) }
                catch { return ResultState(detail: error.localizedDescription, icon: "circle-x", color: "#FF3B30", summary: error.localizedDescription) }
                do {
                    let output = try ScriptOutput.parse(Data(result.utf8))
                    let summary = output.text.map { "Output: \($0)" } ?? "Ran successfully"
                    return ResultState(text: output.text ?? "", detail: summary, good: true, icon: output.icon, color: output.iconColor, level: .all, summary: summary)
                } catch {
                    let summary = "Invalid output — \(error.localizedDescription)"
                    return ResultState(detail: summary, icon: "circle-alert", color: "#FF9500", level: .partial, summary: summary)
                }
            case .ping:
                let host = a.host.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !host.isEmpty, host.range(of: "^[A-Za-z0-9.:_-]{1,253}$", options: .regularExpression) != nil, !host.hasPrefix("-") else { throw error("Enter a valid host name or IP address.") }
                let output = try runProcess("/sbin/ping", ["-c", "1", "-W", "2000", host], timeout: 4, shouldCancel: { Task.isCancelled })
                let pattern = try NSRegularExpression(pattern: "time[=<]([0-9.]+)\\s*ms")
                guard let match = pattern.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)), let range = Range(match.range(at: 1), in: output), let ms = Double(output[range]) else { throw error("Host did not respond.") }
                return ResultState(text: a.thresholdMode ? "" : String(format: "%.0f ms", ms), detail: String(format: "%@ · %.1f ms", host, ms), good: !a.thresholdMode || ms <= a.threshold, pingMilliseconds: ms, level: (!a.thresholdMode || ms <= a.threshold) ? .all : .none)
            case .sites:
                var seen = Set<String>()
                let entries = a.sites.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(6)
                guard !entries.isEmpty else { throw error("Add at least one URL.") }
                var details: [String] = []; var up = 0; var checks: [SiteCheck] = []
                for entry in entries {
                    if Task.isCancelled { return ResultState(detail: "Check cancelled.") }
                    let value = entry.contains("://") ? entry : "https://" + entry
                    guard let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { details.append("\(entry): invalid URL"); checks.append(SiteCheck(url: entry, ok: false)); continue }
                    do { var request = URLRequest(url: url); request.timeoutInterval = 5; let (_, response) = try await URLSession.shared.data(for: request); let code = (response as? HTTPURLResponse)?.statusCode ?? 0; let ok = (200..<400).contains(code); if ok { up += 1 }; details.append("\(entry): \(code)"); checks.append(SiteCheck(url: entry, ok: ok)) } catch { details.append("\(entry): unavailable"); checks.append(SiteCheck(url: entry, ok: false)) }
                }
                return ResultState(detail: details.joined(separator: "\n"), good: up == entries.count, siteChecks: checks, level: up == 0 ? .none : (up == entries.count ? .all : .partial), summary: "\(up)/\(entries.count) up")
            case .usb:
                let available = try USBScanner.scan(shouldCancel: { Task.isCancelled })
                let selected = a.selectedDevices ?? []
                if !selected.isEmpty {
                    let connected = Set(available.map(\.id))
                    let count = selected.filter { connected.contains($0.id) }.count
                    let checks = selected.map { DeviceCheck(id: $0.id, name: $0.name, connected: connected.contains($0.id)) }
                    return ResultState(detail: checks.map { "\($0.name): \($0.connected ? "connected" : "not found")" }.joined(separator: "\n"), good: count == selected.count, deviceChecks: checks, level: count == 0 ? .none : (count == selected.count ? .all : .partial), summary: "\(count)/\(selected.count) connected")
                }
                // Preserve configurations from releases that stored names only.
                let names = a.devices.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard !names.isEmpty else { throw error("Select at least one USB device.") }
                let connected = Set(available.map { $0.name.lowercased() })
                let count = names.filter { connected.contains($0.lowercased()) }.count
                let checks = names.map { DeviceCheck(id: $0, name: $0, connected: connected.contains($0.lowercased())) }
                return ResultState(detail: checks.map { "\($0.name): \($0.connected ? "connected" : "not found")" }.joined(separator: "\n"), good: count == names.count, deviceChecks: checks, level: count == 0 ? .none : (count == names.count ? .all : .partial), summary: "\(count)/\(names.count) connected")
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
                let output = try runProcess("/usr/bin/osascript", ["-e", script], shouldCancel: { Task.isCancelled })
                guard let row = output.components(separatedBy: .newlines).first(where: { $0.components(separatedBy: "\t").first?.caseInsensitiveCompare(a.appName) == .orderedSame }) else { throw error("App not found in the Dock.") }
                let badge = row.components(separatedBy: "\t").dropFirst().first ?? ""
                let lit = !badge.isEmpty && badge != "0"
                let summary = lit ? "\(a.appName): \(badge)" : "\(a.appName): clear"
                return ResultState(text: a.badgeCounter ? (lit ? badge : "0") : "", detail: summary, good: lit, level: lit ? .all : .none, summary: summary)
            }
        } catch { return ResultState(text: a.kind == .ping && !a.thresholdMode ? "—" : "", detail: error.localizedDescription) }
    }
    static func error(_ message: String) -> NSError { NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
}

/// Reads only USB device nodes, not unrelated registry properties.
enum USBScanner {
    static func scan(shouldCancel: () -> Bool = { false }) throws -> [USBDevice] {
        let output = try runProcess("/usr/sbin/ioreg", ["-p", "IOUSB", "-a", "-l", "-w", "0"], timeout: 10, maxOutput: 8 * 1_048_576, shouldCancel: shouldCancel)
        return try parse(Data(output.utf8))
    }
    static func parse(_ data: Data) throws -> [USBDevice] {
        let root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        var devices: [String: USBDevice] = [:]
        func visit(_ value: Any) {
            guard let node = value as? [String: Any] else { return }
            let type = node["IOObjectClass"] as? String ?? ""
            if type == "IOUSBHostDevice" || type == "IOUSBDevice" {
                let rawName = (node["USB Product Name"] as? String) ?? (node["kUSBProductString"] as? String) ?? (node["IORegistryEntryName"] as? String) ?? "Unknown USB Device"
                let name = rawName.replacingOccurrences(of: "@[0-9A-Fa-f]+$", with: "", options: .regularExpression)
                let vendor = (node["idVendor"] as? NSNumber)?.intValue
                let product = (node["idProduct"] as? NSNumber)?.intValue
                let serial = (node["USB Serial Number"] as? String) ?? (node["kUSBSerialNumberString"] as? String)
                let location = (node["locationID"] as? NSNumber)?.stringValue ?? ""
                let id = "\(vendor.map { String(format: "0x%04x", $0) } ?? "")|\(product.map { String(format: "0x%04x", $0) } ?? "")|\(serial.flatMap { $0.isEmpty ? nil : $0 } ?? location)"
                devices[id] = USBDevice(id: id, name: name)
            }
            for child in node["IORegistryEntryChildren"] as? [Any] ?? [] { visit(child) }
        }
        if let roots = root as? [Any] { roots.forEach(visit) } else { visit(root) }
        return devices.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
