import Foundation

/// Reads the previous automation store without changing it. Existing IDs are retained for safe repeat imports.
enum LegacyAutomationImport {
    struct Document: Decodable { let automations: [Record] }
    struct Record: Decodable {
        let id: UUID
        let type: String
        let name: String?
        let enabled: Bool?
        let icon: String?
        let color: String?
        let offColor: String?
        let config: Config
    }
    struct Config: Decodable {
        struct Site: Decodable { let url: String }
        let selectedDevices: [USBDevice]?
        let host: String?
        let mode: String?
        let thresholdMs: Double?
        let sites: [Site]?
        let scriptPath: String?
        let intervalSec: Double?
    }
    struct Plan {
        let automations: [Automation]
        let ignoredCount: Int
    }
    static func parse(_ data: Data) throws -> Plan {
        let source = try JSONDecoder().decode(Document.self, from: data)
        var imported: [Automation] = []
        var ignored = 0
        var seen = Set<UUID>()
        for record in source.automations {
            guard let kind = Kind(rawValue: record.type), kind != .notifications, seen.insert(record.id).inserted else { ignored += 1; continue }
            var automation = Automation(kind: kind)
            automation.id = record.id
            automation.name = record.name?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? kind.label
            automation.enabled = record.enabled ?? true
            automation.icon = record.icon?.nonEmpty ?? "circle"
            automation.color = normalizedColor(record.color, fallback: automation.color)
            automation.offColor = normalizedColor(record.offColor, fallback: automation.offColor)
            switch kind {
            case .usb:
                automation.selectedDevices = record.config.selectedDevices ?? []
            case .ping:
                automation.host = record.config.host?.nonEmpty ?? automation.host
                automation.thresholdMode = record.config.mode == "threshold"
                automation.threshold = min(10_000, max(10, record.config.thresholdMs ?? 200))
            case .sites:
                automation.sites = (record.config.sites ?? []).prefix(6).map(\.url).joined(separator: "\n")
            case .script:
                automation.scriptPath = record.config.scriptPath ?? ""
                automation.interval = min(86_400, max(30, record.config.intervalSec ?? 60))
            case .notifications:
                break
            }
            imported.append(automation)
        }
        return Plan(automations: imported, ignoredCount: ignored)
    }
    static func merge(existing: [Automation], incoming: [Automation], paused: Bool) -> (automations: [Automation], added: Int, skipped: Int) {
        var merged = existing
        var ids = Set(existing.map(\.id))
        var added = 0
        for var automation in incoming where ids.insert(automation.id).inserted {
            if paused { automation.enabled = false }
            merged.append(automation)
            added += 1
        }
        return (merged, added, incoming.count - added)
    }
    private static func normalizedColor(_ value: String?, fallback: String) -> String {
        guard let value else { return fallback }
        let hex = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hex.hasPrefix("#"), (hex.count == 7 || hex.count == 9), hex.dropFirst().allSatisfy({ $0.isHexDigit }) else { return fallback }
        return String(hex.prefix(7)).uppercased()
    }
}
private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
