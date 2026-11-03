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
    var pingMilliseconds: Double? = nil
    var siteChecks: [SiteCheck] = []
}

struct USBDevice: Codable, Identifiable, Equatable {
    var id: String
    var name: String
}

struct SiteCheck: Equatable, Identifiable {
    var id: String { url }
    var url: String
    var ok: Bool
}
struct PingSample: Identifiable {
    let id = UUID()
    let time: Date
    let milliseconds: Double?
}
struct SiteSample {
    let time: Date
    let ok: Bool
}
struct History {
    private(set) var pings: [String: [PingSample]] = [:]
    private(set) var sites: [String: [SiteSample]] = [:]
    mutating func recordPing(host: String, milliseconds: Double?, at now: Date = Date()) {
        var samples = pings[host, default: []].filter { $0.time >= now.addingTimeInterval(-900) }
        samples.append(PingSample(time: now, milliseconds: milliseconds))
        pings[host] = samples
    }
    mutating func recordSites(_ checks: [SiteCheck], at now: Date = Date()) {
        for check in checks {
            var samples = sites[check.url, default: []].filter { $0.time >= now.addingTimeInterval(-86400) }
            samples.append(SiteSample(time: now, ok: check.ok))
            sites[check.url] = samples
        }
    }
    func pingSamples(host: String, at now: Date = Date()) -> [PingSample] { pings[host, default: []].filter { $0.time >= now.addingTimeInterval(-900) } }
    func availability(url: String, at now: Date = Date()) -> Double? {
        let samples = sites[url, default: []].filter { $0.time >= now.addingTimeInterval(-86400) }
        guard !samples.isEmpty else { return nil }
        return 100 * Double(samples.filter(\.ok).count) / Double(samples.count)
    }
}
