import SwiftUI
import AppKit
import ApplicationServices

private let pageColor = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0.06, green: 0.06, blue: 0.06, alpha: 1) : NSColor(srgbRed: 0.98, green: 0.98, blue: 0.98, alpha: 1)
})
private let panelColor = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0.09, green: 0.09, blue: 0.09, alpha: 1) : .white
})
private let palette = ["#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#30B0C7", "#32ADE6", "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#A2845E", "#8E8E93"]

struct MainView: View {
    @EnvironmentObject var store: Store
    @State private var openAI = false
    @State private var creation: Automation?
    @State private var importPreview: ImportPreview?
    @State private var importMessage: String?
    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 200)
            Divider()
            VStack(spacing: 0) {
                if let draft = creation {
                    EditorView(automation: draft, result: nil, openAI: $openAI, isNew: true, save: { updated in
                        guard store.saveAutomation(updated) else { return false }
                        creation = nil; store.selected = nil; return true
                    }, back: { creation = nil }, delete: { creation = nil }).id(draft.id)
                } else if let id = store.selected, let automation = store.automations.first(where: { $0.id == id }) {
                    EditorView(automation: automation, result: store.results[id], openAI: $openAI, isNew: false, save: { updated in
                        guard store.saveAutomation(updated) else { return false }
                        store.selected = nil; return true
                    }, back: { store.selected = nil }, delete: { store.delete(id) }).id(id)
                } else { HomeView(create: { beginCreation($0) }, createWithAI: { beginCreation(.script); openAI = true }) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(pageColor)
        .onChange(of: store.selected) { selection in if selection != nil { creation = nil } }
        .sheet(item: $importPreview) { preview in
            ImportPreviewView(preview: preview, existing: store.automations) { paused in
                do {
                    let result = try store.importGlaze(preview.plan.automations, paused: paused)
                    importMessage = "Imported \(result.added) automation(s); skipped \(result.skipped) already present."
                } catch { importMessage = "Could not save the import: \(error.localizedDescription)" }
            }
        }
        .alert("Import from Glaze", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) { Button("OK") { importMessage = nil } } message: { Text(importMessage ?? "") }
        .overlay(alignment: .bottom) { if !store.message.isEmpty { Text(store.message).foregroundStyle(.red).padding().background(.regularMaterial) } }
    }
    private func sidebarColor(_ automation: Automation) -> Color {
        if automation.kind == .script {
            return store.results[automation.id]?.color.map { Color(nsColor: NSColor(hex: $0)) } ?? .secondary
        }
        return Color(nsColor: NSColor(hex: automation.color))
    }
    private func beginCreation(_ kind: Kind) { store.selected = nil; creation = Automation(kind: kind) }
    private func chooseGlazeStore() {
        let panel = NSOpenPanel()
        panel.title = "Select the Glaze HyperTray store"
        panel.prompt = "Review Import"
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        let defaultDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("app.glaze.macos.5c8klvn1", isDirectory: true)
        if FileManager.default.fileExists(atPath: defaultDirectory.path) { panel.directoryURL = defaultDirectory }
        if panel.runModal() == .OK, let url = panel.url {
            do { importPreview = ImportPreview(plan: try GlazeImport.parse(Data(contentsOf: url)), source: url.lastPathComponent) }
            catch { importMessage = "Could not read the Glaze store: \(error.localizedDescription)" }
        }
    }
    private var creationMenuItems: some View {
        ForEach([Kind.usb, .ping, .sites, .script]) { kind in
            Button { beginCreation(kind) } label: { Label { Text(kind.cardTitle) } icon: { Glyph(name: kind.symbol, size: 16).accessibilityHidden(true) } }
                .accessibilityLabel(kind.cardTitle)
        }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("HyperTray").font(.headline); Spacer()
                Menu { creationMenuItems } label: { Glyph(name: "plus", size: 16).accessibilityHidden(true) }
                    .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("New automation").help("New automation")
            }.padding(16)
            Divider()
            if store.automations.isEmpty {
                VStack(alignment: .leading, spacing: 4) { Text("No automations").font(.callout.weight(.medium)); Text("Create one to drive a menu-bar icon.").font(.caption).foregroundStyle(.secondary) }.padding(16)
            }
            ScrollView {
                VStack(spacing: 3) {
                    ForEach(store.automations) { a in
                        Button { creation = nil; store.selected = a.id } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Glyph(name: a.kind == .script ? (store.results[a.id]?.icon ?? "terminal") : a.icon, size: 16).foregroundColor(sidebarColor(a)).opacity(a.enabled ? 1 : 0.4).padding(.top, 3)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 5) { Text(a.name).lineLimit(1); Text(a.kind.shortLabel).foregroundStyle(.tertiary).font(.caption); if !a.enabled { Text("Paused").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2).background(.quaternary, in: Capsule()) } }
                                    Text(a.enabled ? (store.results[a.id]?.summary ?? store.results[a.id]?.detail.components(separatedBy: "\n").first ?? "Waiting") : "Paused").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }; Spacer(minLength: 0)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 9)
                                .background(store.selected == a.id ? Color.primary.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain)
                    }
                }.padding(10)
            }
            Spacer(minLength: 0)
            Menu { creationMenuItems } label: { HStack { Glyph(name: "plus", size: 15).accessibilityHidden(true); Text("New Automation"); Spacer() }.padding(10).contentShape(Rectangle()) }
                .menuStyle(.borderlessButton).accessibilityLabel("New Automation").padding(.horizontal, 10)
            Button("Import from Glaze…", action: chooseGlazeStore).buttonStyle(.link).font(.caption).padding(.horizontal, 20).padding(.bottom, 14)
        }.background(panelColor)
    }
}
extension Kind {
    var shortLabel: String { switch self { case .usb: return "USB"; case .ping: return "Ping"; case .sites: return "Uptime"; case .script: return "Script"; case .notifications: return "Notifications" } }
    var cardTitle: String { switch self { case .usb: return "USB Device Monitor"; case .ping: return "Ping / Latency"; case .sites: return "Uptime Monitor"; case .script: return "Custom Script"; case .notifications: return "Notifications" } }
    var description: String { switch self { case .usb: return "Show connected USB devices in your menu bar."; case .ping: return "Monitor a host or service latency. See results at a glance."; case .sites: return "Check if a website or service is up. See results at a glance."; case .script: return "Run your own script and display its JSON output."; case .notifications: return "Mirror an app’s Dock badge in your menu bar." } }
    var tint: Color { switch self { case .usb: return .green; case .ping: return .cyan; case .sites: return .purple; case .script: return .orange; case .notifications: return .pink } }
}
struct HomeView: View {
    var create: (Kind) -> Void
    var createWithAI: () -> Void
    var body: some View {
        ScrollView {
            VStack(spacing: 30) {
                VStack(spacing: 8) {
                    AnimatedLogo().frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 21)).accessibilityLabel("HyperTray")
                    Text("Create a new automation").font(.system(size: 25, weight: .bold))
                    Text("A tray automation drives a menu-bar icon from live system status. Choose a type to get started.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach([Kind.usb, .ping, .sites, .script], id: \.self) { kind in
                        VStack(alignment: .leading, spacing: 12) {
                            Button { create(kind) } label: {
                                VStack(alignment: .leading, spacing: 14) {
                                    HStack { Glyph(name: kind.symbol, size: 20).foregroundStyle(kind.tint).frame(width: 40, height: 40).background(kind.tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 9)); Spacer(); Glyph(name: "chevron-right", size: 16).foregroundStyle(.tertiary) }
                                    VStack(alignment: .leading, spacing: 3) { Text(kind.cardTitle).font(.headline); Text(kind.description).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if kind == .script {
                                Button(action: createWithAI) { HStack { Glyph(name: "sparkles", size: 16); Text("Let AI create one for you").font(.callout.weight(.semibold)); Spacer() }.foregroundStyle(.purple).padding(10).background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 8)) }.buttonStyle(.plain)
                            }
                            Spacer(minLength: 0)
                        }.padding(16).frame(maxWidth: .infinity, minHeight: 145, alignment: .topLeading).background(panelColor, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(.primary.opacity(0.12)))
                    }
                }
            }.frame(maxWidth: 672).padding(.horizontal, 32).padding(.vertical, 48).frame(maxWidth: .infinity)
        }
    }
}
struct EditorView: View {
    @EnvironmentObject private var store: Store
    let automation: Automation
    let result: ResultState?
    @Binding var openAI: Bool
    let isNew: Bool
    let save: (Automation) -> Bool
    let back: () -> Void
    let delete: () -> Void
    @State private var draft: Automation
    @State private var showAI = false
    @State private var showIcons = false
    @State private var confirmDelete = false
    @State private var siteRows: [SiteRow]
    @State private var validationMessage: String?
    @State private var availableUSB: [USBDevice] = []
    @State private var usbError = ""
    init(automation: Automation, result: ResultState?, openAI: Binding<Bool>, isNew: Bool, save: @escaping (Automation) -> Bool, back: @escaping () -> Void, delete: @escaping () -> Void) {
        self.automation = automation; self.result = result; _openAI = openAI; self.isNew = isNew; self.save = save; self.back = back; self.delete = delete; _draft = State(initialValue: automation); _siteRows = State(initialValue: automation.sites.components(separatedBy: .newlines).filter { !$0.isEmpty }.map { SiteRow(value: $0) })
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button(action: back) { Glyph(name: "chevron-left", size: 18).padding(7) }.buttonStyle(.bordered).clipShape(Circle()).help("Automations")
                Text(isNew ? "New Automation" : "Edit Automation").font(.title3.weight(.semibold)); Spacer()
                Text("Enabled").foregroundStyle(.secondary); Toggle("Enabled", isOn: $draft.enabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                Button("Save") { saveDraft() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }.padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    HStack(spacing: 25) {
                        Glyph(name: previewIcon, size: 78).foregroundColor(previewColor).frame(width: 90, height: 90)
                        VStack(alignment: .leading, spacing: 7) {
                            HStack { Glyph(name: draft.kind.symbol, size: 15); Text(draft.kind.shortLabel) }.font(.caption).foregroundStyle(.secondary)
                            Text(draft.name).font(.title2.bold())
                            Text(previewSummary).font(.caption.weight(.semibold)).foregroundStyle(previewLevel == .all ? Color.green : (previewLevel == .partial ? Color.orange : Color.secondary)).padding(.horizontal, 8).padding(.vertical, 4).background(.primary.opacity(0.07), in: Capsule())
                        }
                    }
                    section("General") {
                        settingRow("Name") { TextField("Name", text: $draft.name).textFieldStyle(.roundedBorder).frame(maxWidth: 220) }
                        if draft.kind != .script {
                            Divider()
                            settingRow("Icon", subtitle: "Glyph shown in the menu bar.") { Button { showIcons = true } label: { HStack { Glyph(name: draft.icon, size: 17); Text("Choose icon…") } }.buttonStyle(.borderless) }
                            settingRow("On color", subtitle: "Fills the icon as the status becomes active.") { ColorSwatches(value: $draft.color, label: "On color") }
                            settingRow("Off color", subtitle: "Shown for the unfilled portion.") { ColorSwatches(value: $draft.offColor, label: "Off color") }
                        }
                    }
                    configuration
                    if !isNew {
                        section("Danger Zone") {
                            HStack { VStack(alignment: .leading, spacing: 4) { Text("Delete this automation"); Text("Removes its menu-bar icon and configuration.").font(.caption).foregroundStyle(.secondary) }; Spacer(); Button("Delete", role: .destructive) { confirmDelete = true } }
                        }
                    }
                }.frame(maxWidth: 630, alignment: .leading).padding(32).frame(maxWidth: .infinity)
            }
        }.onAppear { if openAI && draft.kind == .script { showAI = true; openAI = false } }
        .task(id: draft.kind) {
            guard draft.kind == .usb else { return }
            while !Task.isCancelled {
                await scanUSB()
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
        .sheet(isPresented: $showAI) { AIView(path: $draft.scriptPath) }
        .sheet(isPresented: $showIcons) { IconPicker(selection: $draft.icon) }
        .confirmationDialog("Delete this automation?", isPresented: $confirmDelete) { Button("Delete", role: .destructive, action: delete) }
        .alert("Check websites", isPresented: Binding(get: { validationMessage != nil }, set: { if !$0 { validationMessage = nil } })) { Button("OK") { validationMessage = nil } } message: { Text(validationMessage ?? "") }
    }
    private var previewLevel: StatusLevel {
        guard draft.enabled else { return .none }
        if draft.kind == .usb {
            let checks = USBStatus.checks(available: availableUSB, selected: draft.selectedDevices ?? [], legacyNames: draft.devices)
            let connected = checks.filter(\.connected).count
            return connected == 0 ? .none : (connected == checks.count ? .all : .partial)
        }
        return result?.level ?? .none
    }
    private var previewIcon: String {
        if !draft.enabled { return "pause" }
        if draft.kind == .script { return result?.icon.flatMap { Lucide.names.contains($0) ? $0 : nil } ?? "terminal" }
        return draft.icon
    }
    private var previewColor: Color {
        if !draft.enabled { return .secondary }
        if draft.kind == .script { return result?.color.map { Color(nsColor: NSColor(hex: $0)) } ?? .secondary }
        switch previewLevel { case .none: return Color(nsColor: NSColor(hex: draft.offColor)); case .partial: return .orange; case .all: return Color(nsColor: NSColor(hex: draft.color)) }
    }
    private var previewSummary: String {
        if !draft.enabled { return "Paused" }
        if draft.kind == .usb {
            let checks = USBStatus.checks(available: availableUSB, selected: draft.selectedDevices ?? [], legacyNames: draft.devices)
            return checks.isEmpty ? "No devices selected" : "\(checks.filter(\.connected).count)/\(checks.count) connected"
        }
        return isNew ? "Save to start monitoring" : (result?.summary ?? result?.detail.components(separatedBy: "\n").first ?? "Checking…")
    }
    private func saveDraft() {
        if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft.name = automation.name }
        if draft.kind == .script { draft.interval = min(86_400, max(30, draft.interval.isFinite ? draft.interval : 60)) }
        if draft.kind == .ping {
            draft.threshold = min(10_000, max(10, draft.threshold.isFinite ? draft.threshold.rounded() : 200))
            let host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
            draft.host = host.isEmpty ? "1.1.1.1" : host
        }
        if draft.kind == .sites {
            do {
                let normalized = try SiteInput.normalize(siteRows.map(\.value))
                draft.sites = normalized.joined(separator: "\n")
                siteRows = normalized.map { SiteRow(value: $0) }
            } catch { validationMessage = error.localizedDescription; return }
        }
        _ = save(draft)
    }
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { Text(title).font(.headline); VStack(spacing: 0, content: content).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(panelColor, in: RoundedRectangle(cornerRadius: 12)) }
    }
    private func settingRow<Content: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 14) { VStack(alignment: .leading, spacing: 4) { Text(title); if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) } }.frame(maxWidth: .infinity, alignment: .leading); content() }.padding(.vertical, 12)
    }
    @ViewBuilder private var configuration: some View {
        switch draft.kind {
        case .ping:
            section("Ping") {
                settingRow("Host", subtitle: "A hostname or IP address, e.g. 1.1.1.1 or example.com.") { TextField("1.1.1.1", text: $draft.host).textFieldStyle(.roundedBorder).frame(width: 220) }
                Divider()
                settingRow("Mode", subtitle: draft.thresholdMode ? "Light up the icon when latency is under the threshold." : "Show the round-trip time as text in the menu bar.") { Picker("Mode", selection: $draft.thresholdMode) { Text("Show ms").tag(false); Text("Below threshold").tag(true) }.labelsHidden().pickerStyle(.segmented).frame(width: 220) }
                if draft.thresholdMode { settingRow("Threshold (ms)", subtitle: "Latency at or below this counts as good.") { TextField("Threshold", value: $draft.threshold, format: .number).textFieldStyle(.roundedBorder).frame(width: 100) } }
            }
            if !isNew {
                section("Latency (last 15 minutes)") {
                    PingDetails(samples: store.history.pingSamples(host: automation.host), color: Color(nsColor: NSColor(hex: draft.color)), threshold: draft.thresholdMode ? draft.threshold : nil)
                }
            }
        case .sites:
            section("Websites (\(siteRows.count)/\(SiteInput.maximum))") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("The icon shows how many of these sites respond.").font(.caption).foregroundStyle(.secondary)
                    if siteRows.isEmpty { Text("No sites added").font(.callout.weight(.medium)); Text("Add a website URL to start checking its availability.").font(.caption).foregroundStyle(.secondary) }
                    ForEach($siteRows) { $row in
                        HStack {
                            Glyph(name: "globe", size: 16).foregroundStyle(.secondary)
                            TextField("https://example.com", text: $row.value).textFieldStyle(.roundedBorder)
                            Button { siteRows.removeAll { $0.id == row.id } } label: { Glyph(name: "trash-2", size: 16) }.buttonStyle(.borderless).help("Remove website")
                        }
                    }
                    Button { siteRows.append(SiteRow(value: "")) } label: { HStack { Glyph(name: "plus", size: 14); Text("Add Site") } }.disabled(siteRows.count >= SiteInput.maximum)
                    if siteRows.count >= SiteInput.maximum { Text("Site limit reached.").font(.caption).foregroundStyle(.secondary) }
                }
            }
            if !isNew, let checks = result?.siteChecks, !checks.isEmpty {
                section("Uptime (last 24 hours)") {
                    VStack(spacing: 10) {
                        ForEach(checks) { check in
                            HStack {
                                Glyph(name: "globe", size: 16).foregroundStyle(check.ok ? Color.green : Color.secondary)
                                Text(check.url).lineLimit(1); Spacer()
                                Text(store.history.availability(url: check.url).map { String(format: "%.1f%%", $0) } ?? "—").monospacedDigit().foregroundStyle(.secondary)
                                Text(check.ok ? "Up" : "Down").font(.caption.weight(.semibold)).foregroundStyle(check.ok ? Color.green : Color.secondary)
                            }
                        }
                    }
                }
            }
        case .usb:
            section("Monitored Devices (\((draft.selectedDevices ?? []).count + USBStatus.legacyNames(draft.devices).count))") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("The icon turns on once every selected device is connected.").font(.caption).foregroundStyle(.secondary)
                    if (draft.selectedDevices ?? []).isEmpty && USBStatus.legacyNames(draft.devices).isEmpty {
                        Text("No devices monitored yet").font(.callout.weight(.medium))
                        Text("Select USB devices below.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(draft.selectedDevices ?? []) { device in
                        let connected = availableUSB.contains { $0.id == device.id }
                        HStack {
                            Glyph(name: "usb", size: 17).foregroundStyle(connected ? Color.green : Color.secondary)
                            Text(device.name); Spacer()
                            Text(connected ? "Connected" : "Disconnected").font(.caption.weight(.semibold)).foregroundStyle(connected ? Color.green : Color.secondary)
                            Button { toggleUSB(device, enabled: false) } label: { Glyph(name: "x", size: 15) }.buttonStyle(.borderless).help("Stop monitoring \(device.name)")
                        }.padding(.vertical, 6)
                    }
                    ForEach(USBStatus.legacyNames(draft.devices), id: \.self) { name in
                        let connected = availableUSB.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
                        HStack {
                            Glyph(name: "usb", size: 17).foregroundStyle(connected ? Color.green : Color.secondary)
                            Text(name); Spacer()
                            Text(connected ? "Connected" : "Disconnected").font(.caption.weight(.semibold)).foregroundStyle(connected ? Color.green : Color.secondary)
                            Button { removeLegacyUSB(name) } label: { Glyph(name: "x", size: 15) }.buttonStyle(.borderless).help("Stop monitoring \(name)")
                        }.padding(.vertical, 6)
                    }
                }
            }
            section("Available USB Devices") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Connect a device and check it to start monitoring.").font(.caption).foregroundStyle(.secondary)
                    if !usbError.isEmpty { Text(usbError).foregroundStyle(.red) }
                    if availableUSB.isEmpty && usbError.isEmpty {
                        Text("No USB devices detected").font(.callout.weight(.medium))
                        Text("Plug in a USB device and it will appear here automatically.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(availableUSB) { device in
                        let checked = isMonitoringUSB(device)
                        Toggle(isOn: Binding(get: { isMonitoringUSB(device) }, set: { toggleUSB(device, enabled: $0) })) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                    if let manufacturer = device.manufacturer, !manufacturer.isEmpty { Text(manufacturer).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                if checked { Text("Monitored").font(.caption.weight(.semibold)).foregroundStyle(.green) }
                            }
                        }.toggleStyle(.checkbox).padding(.vertical, 5)
                    }
                    Button("Scan USB Devices") { Task { await scanUSB() } }
                }
            }
        case .notifications:
            section("Notification Settings") {
                settingRow("Dock app name") { TextField("App name", text: $draft.appName).textFieldStyle(.roundedBorder).frame(width: 220) }
                settingRow("Show badge text") { Toggle("Show badge text", isOn: $draft.badgeCounter).labelsHidden() }
                Button("Request Accessibility access") { let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary; _ = AXIsProcessTrustedWithOptions(options) }
            }
        case .script:
            section("Script") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Run any bash script on a timer — its JSON output drives the menu bar."); Link("See the scripting docs", destination: URL(string: "https://hypertray.app/docs/scripts")!) }.font(.caption).foregroundStyle(.secondary)
                    settingRow("Script path", subtitle: "Absolute path to a bash script.") { HStack { TextField("/Users/you/status.sh", text: $draft.scriptPath).textFieldStyle(.roundedBorder); Button("Choose…") { let panel = NSOpenPanel(); panel.canChooseDirectories = false; if panel.runModal() == .OK { draft.scriptPath = panel.url?.path ?? "" } } }.frame(maxWidth: 300) }
                    Divider()
                    settingRow(draft.scriptPath.isEmpty ? "No script yet?" : "Need help editing the script?", subtitle: draft.scriptPath.isEmpty ? "Let AI write one from a description, then save it to your Mac." : "Describe the change you want and let AI update it.") {
                        Button { showAI = true } label: { HStack { Glyph(name: "sparkles", size: 16); Text(draft.scriptPath.isEmpty ? "Generate with AI" : "Edit with AI") } }.foregroundStyle(.purple)
                    }
                    Divider()
                    settingRow("Run every", subtitle: "How often to run the script. Minimum 30 seconds.") { HStack { TextField("Interval", value: $draft.interval, format: .number).textFieldStyle(.roundedBorder).frame(width: 90); Text("seconds").foregroundStyle(.secondary) } }
                }
            }
        }
    }
    private func isMonitoringUSB(_ device: USBDevice) -> Bool {
        (draft.selectedDevices ?? []).contains { $0.id == device.id } || USBStatus.legacyNames(draft.devices).contains { $0.caseInsensitiveCompare(device.name) == .orderedSame }
    }
    private func toggleUSB(_ device: USBDevice, enabled: Bool) {
        var selected = draft.selectedDevices ?? []
        selected.removeAll { $0.id == device.id }
        if enabled { selected.append(USBDevice(id: device.id, name: device.name)) }
        removeLegacyUSB(device.name)
        draft.selectedDevices = selected
    }
    private func removeLegacyUSB(_ name: String) {
        draft.devices = USBStatus.legacyNames(draft.devices).filter { $0.caseInsensitiveCompare(name) != .orderedSame }.joined(separator: "\n")
    }
    private func scanUSB() async {
        let worker = Task.detached { try USBScanner.scan(shouldCancel: { Task.isCancelled }) }
        do {
            let devices = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
            guard !Task.isCancelled else { return }
            availableUSB = devices; usbError = ""
        } catch { if !Task.isCancelled { usbError = "Could not scan USB devices: \(error.localizedDescription)" } }
    }

}
struct ColorSwatches: View {
    @Binding var value: String
    let label: String
    var body: some View {
        HStack(spacing: 5) {
            ForEach(palette, id: \.self) { hex in
                Button { value = hex } label: { ZStack { Circle().fill(Color(nsColor: NSColor(hex: hex))); if value.uppercased() == hex { Glyph(name: "check", size: 11).foregroundStyle(.white) } }.frame(width: 20, height: 20).overlay(Circle().stroke(value.uppercased() == hex ? Color.white : .clear, lineWidth: 2)) }.buttonStyle(.plain).help(hex)
            }
            ColorPicker(label, selection: Binding(get: { Color(nsColor: NSColor(hex: value)) }, set: { color in if let rgb = NSColor(color).usingColorSpace(.sRGB) { value = String(format: "#%02X%02X%02X", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255), Int(rgb.blueComponent * 255)) } }), supportsOpacity: false).labelsHidden().frame(width: 42)
        }
    }
}
struct IconPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: String
    @State private var query = ""
    private var filtered: [String] { Lucide.search(query) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose Icon").font(.title2.bold())
            Text("Search the icon library.").foregroundStyle(.secondary)
            TextField("Search icons…", text: $query).textFieldStyle(.roundedBorder).onSubmit { if let first = filtered.first { choose(first) } }
            ScrollView {
                if filtered.isEmpty {
                    Text("No icons found.").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(20)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(filtered, id: \.self) { name in
                            Button { choose(name) } label: {
                                HStack(spacing: 12) {
                                    Glyph(name: name, size: 17).accessibilityHidden(true)
                                    Text(name); Spacer()
                                    if Lucide.canonical(selection) == name { Glyph(name: "check", size: 16).accessibilityHidden(true) }
                                }.padding(.horizontal, 10).padding(.vertical, 8).contentShape(Rectangle())
                                    .background(Lucide.canonical(selection) == name ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }.buttonStyle(.plain).accessibilityLabel(name)
                        }
                    }
                }
            }
            HStack { Text("\(filtered.count) icons").font(.caption).foregroundStyle(.secondary); Spacer(); Button("Cancel") { dismiss() } }
        }.padding(20).frame(width: 520, height: 480)
    }
    private func choose(_ name: String) { selection = name; dismiss() }
}

struct AIView: View {
    private enum Step { case prompt, generating, review }
    @Environment(\.dismiss) var dismiss
    @Binding var path: String
    @State private var provider = "claude"
    @State private var prompt = ""
    @State private var changeRequest = ""
    @State private var name = "hypertray-script"
    @State private var script = ""
    @State private var status = ""
    @State private var step: Step = .prompt
    @State private var requestTask: Task<Void, Never>?
    @State private var requestID: UUID?
    @State private var revising = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(step == .review ? "Review your script" : "Generate a script with AI").font(.title2.bold())
            Text(step == .review ? "Edit the script or ask for changes, then save it to your Mac." : "Describe the automation you want. AI will write a bash script that drives the menu-bar icon.")
                .foregroundStyle(.secondary)
            Picker("CLI", selection: $provider) { Text("Claude").tag("claude"); Text("Codex").tag("codex") }.pickerStyle(.segmented).disabled(step == .generating)
            switch step {
            case .prompt:
                TextEditor(text: $prompt).font(.body).frame(height: 100).border(.quaternary)
                    .overlay(alignment: .topLeading) { if prompt.isEmpty { Text("e.g. Show a cloud icon that turns red when my API health endpoint stops returning 200").foregroundStyle(.tertiary).padding(8).allowsHitTesting(false) } }
                Spacer(minLength: 0)
            case .generating:
                HStack { ProgressView().controlSize(.small); Text("Writing your script…").foregroundStyle(.secondary) }
                if revising { TextEditor(text: .constant(script)).font(.system(.body, design: .monospaced)).disabled(true).border(.quaternary) }
                else { Spacer(minLength: 0) }
            case .review:
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) { Text("Script name"); Text("Used as the default file name when you save.").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    TextField("hypertray-script", text: $name).textFieldStyle(.roundedBorder).frame(width: 230)
                }
                Text("Script").font(.callout.weight(.semibold))
                TextEditor(text: $script).font(.system(.body, design: .monospaced)).border(.quaternary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ask for changes").font(.callout.weight(.semibold))
                    TextField("e.g. Use a battery icon and show the percentage as the text", text: $changeRequest).textFieldStyle(.roundedBorder)
                    HStack { Spacer(); Button("Regenerate") { generate(revise: true) }.disabled(changeRequest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
                }.padding(12).overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            }
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
            HStack {
                if step == .generating {
                    Button("Stop") { cancelRequest() }
                } else {
                    Button(step == .review ? "Discard" : "Cancel") { dismiss() }
                }
                Spacer()
                if step == .prompt {
                    Button("Generate") { generate(revise: false) }.buttonStyle(.borderedProminent).disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else if step == .review {
                    Button("Save Script…") { saveScript() }.buttonStyle(.borderedProminent).disabled(script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }.padding(24).frame(width: step == .prompt ? 520 : 680, height: step == .prompt ? 340 : 620)
        .onAppear(perform: loadExistingScript).onDisappear { requestTask?.cancel() }
    }
    private func loadExistingScript() {
        guard !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            script = try String(contentsOfFile: path, encoding: .utf8)
            name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            step = .review
            status = "Loaded existing script for review."
        } catch { status = "Could not read the selected script: \(error.localizedDescription)" }
    }
    private func saveScript() {
        let panel = NSSavePanel()
        let existing = URL(fileURLWithPath: path)
        let filename = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        let base = filename.isEmpty ? "hypertray-script" : filename
        panel.nameFieldStringValue = base.lowercased().hasSuffix(".sh") ? base : base + ".sh"
        if !path.isEmpty { panel.directoryURL = existing.deletingLastPathComponent() }
        if panel.runModal() == .OK, let url = panel.url {
            do { try (script.hasSuffix("\n") ? script : script + "\n").write(to: url, atomically: true, encoding: .utf8); path = url.path; dismiss() }
            catch { status = error.localizedDescription }
        }
    }
    private func cancelRequest() {
        requestID = nil
        requestTask?.cancel()
        requestTask = nil
        status = ""
        step = revising ? .review : .prompt
    }
    private func generate(revise: Bool) {
        let requestedChange = revise ? changeRequest : prompt
        let request = ScriptGeneration.request(description: requestedChange, currentScript: revise ? script : nil)
        let chosen = provider
        let id = UUID()
        requestID = id; revising = revise; step = .generating; status = ""
        requestTask = Task {
            let worker = Task.detached {
                // A login shell locates CLI installations configured in the user's PATH.
                let command = chosen == "claude" ? "exec claude -p --tools '' --disallowedTools 'mcp__*'" : "exec codex exec --skip-git-repo-check --sandbox read-only -"
                return try runProcess("/bin/zsh", ["-lc", command], timeout: 180, input: request, shouldCancel: { Task.isCancelled })
            }
            do {
                let output = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                guard !Task.isCancelled, requestID == id else { return }
                script = try ScriptGeneration.cleanOutput(output)
                if revise { changeRequest = "" }
                step = .review
            } catch {
                guard !Task.isCancelled, requestID == id else { return }
                status = error.localizedDescription
                step = revise ? .review : .prompt
            }
            requestID = nil; requestTask = nil
        }
    }
}

struct ImportPreview: Identifiable {
    let id = UUID()
    let plan: GlazeImport.Plan
    let source: String
}
struct ImportPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    let preview: ImportPreview
    let existing: [Automation]
    let performImport: (Bool) -> Void
    @State private var paused = true
    private var knownIDs: Set<UUID> { Set(existing.map(\.id)) }
    private var newAutomations: [Automation] { preview.plan.automations.filter { !knownIDs.contains($0.id) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Import from Glaze").font(.title2.bold())
            Text("Review automations from \(preview.source). Items with matching IDs are skipped; existing automations are never overwritten.").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(preview.plan.automations) { automation in
                        HStack { Glyph(name: automation.icon, size: 16); Text(automation.name); Spacer(); Text(knownIDs.contains(automation.id) ? "Already imported" : automation.kind.shortLabel).foregroundStyle(.secondary) }.padding(8)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: 100, maxHeight: 260)
            if preview.plan.ignoredCount > 0 { Text("\(preview.plan.ignoredCount) unsupported item(s) will be skipped.").font(.caption).foregroundStyle(.secondary) }
            Toggle("Import paused", isOn: $paused)
            Text(paused ? "Resume each automation when you are ready. Script paths are kept, not copied." : "Enabled automations, including scripts, will run immediately. Script paths are kept, not copied.").font(.caption).foregroundStyle(.secondary)
            HStack { Button("Cancel") { dismiss() }; Spacer(); Button("Import \(newAutomations.count) Automations") { dismiss(); performImport(paused) }.buttonStyle(.borderedProminent).disabled(newAutomations.isEmpty) }
        }.padding(24).frame(width: 540)
    }
}
