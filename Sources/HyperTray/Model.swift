import Foundation

enum Kind: String, Codable, CaseIterable, Identifiable {
    case usb, notifications, ping, sites, script
    var id: String { rawValue }
    var label: String { switch self { case .usb: return "USB Devices"; case .notifications: return "Dock Badge"; case .ping: return "Ping"; case .sites: return "Site Monitor"; case .script: return "Script Output" } }
    var symbol: String { switch self { case .usb: return "cable.connector"; case .notifications: return "bell"; case .ping: return "network"; case .sites: return "globe"; case .script: return "terminal" } }
}
struct Automation: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var kind: Kind
    var enabled = true
    var icon = ""
    var color = "#34C759"
    var offColor = "#8E8E93"
    var interval = 30.0
    var host = "1.1.1.1"
    var threshold = 200.0
    var thresholdMode = false
    var sites = ""
    var devices = "" // Legacy name-based selections.
    var selectedDevices: [USBDevice]? = nil
    var appName = ""
    var badgeCounter = true
    var scriptPath = ""
    init(kind: Kind) {
        self.kind = kind; self.name = kind.label; self.icon = kind.symbol
        switch kind { case .usb, .notifications: interval = 4; case .ping: interval = 15; case .sites: interval = 30; case .script: interval = 60 }
    }
}
struct ScriptOutput: Decodable, Equatable {
    var icon: String?
    var text: String?
    var iconColor: String?
    enum CodingKeys: String, CodingKey { case icon, text; case iconColor = "icon_color" }
    static func parse(_ data: Data) throws -> ScriptOutput {
        var output = try JSONDecoder().decode(Self.self, from: data)
        output.icon = output.icon?.trimmingCharacters(in: .whitespacesAndNewlines)
        output.text = output.text?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !(output.icon ?? "").isEmpty || !(output.text ?? "").isEmpty else { throw NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: "Set at least an icon or text."]) }
        if let text = output.text { output.text = String(text.prefix(10)) }
        return output
    }
}
struct ResultState {
    var text = ""
    var detail = "Waiting for first check"
    var good = false
    var icon: String? = nil
    var color: String? = nil
}

struct USBDevice: Codable, Identifiable, Equatable {
    var id: String
    var name: String
}
