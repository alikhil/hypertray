import SwiftUI
import AppKit
import ApplicationServices

struct MainView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationSplitView {
            VStack {
                List(selection: $store.selected) {
                    ForEach(store.automations) { a in
                        HStack { Image(systemName: a.icon).frame(width: 22); VStack(alignment: .leading) { Text(a.name); Text(a.enabled ? (store.results[a.id]?.detail.components(separatedBy: "\n").first ?? "Waiting") : "Paused").font(.caption).foregroundStyle(.secondary).lineLimit(1) } }.tag(a.id)
                    }
                }
                Menu { ForEach(Kind.allCases) { kind in Button(kind.label, systemImage: kind.symbol) { store.add(kind) } } } label: { Label("New Automation", systemImage: "plus") }.padding()
            }.navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            if let id = store.selected, let index = store.automations.firstIndex(where: { $0.id == id }) {
                EditorView(automation: $store.automations[index], result: store.results[id], save: store.save, delete: { store.delete(id) }).id(id)
            } else {
                VStack(spacing: 16) { Image(systemName: "sparkles.rectangle.stack").font(.system(size: 48)).foregroundStyle(.tint); Text("Create a new automation").font(.largeTitle.bold()); Text("Choose a signal to put in your menu bar.").foregroundStyle(.secondary); HStack { ForEach(Kind.allCases) { kind in Button(kind.label) { store.add(kind) } } } }.padding()
            }
        }.overlay(alignment: .bottom) { if !store.message.isEmpty { Text(store.message).foregroundStyle(.red).padding().background(.regularMaterial) } }
    }
}
struct EditorView: View {
    @Binding var automation: Automation
    var result: ResultState?
    var save: () -> Void
    var delete: () -> Void
    @State private var showAI = false
    @State private var confirmDelete = false
    @State private var availableUSB: [USBDevice] = []
    @State private var usbError = ""
    var body: some View {
        Form {
            Section { Text(automation.kind.label).font(.title.bold()); Text(result?.detail ?? "Waiting for first check").foregroundStyle(.secondary).textSelection(.enabled) }
            Section("Appearance") {
                TextField("Name", text: $automation.name)
                TextField("SF Symbol name", text: $automation.icon)
                TextField("On color (#RRGGBB)", text: $automation.color)
                TextField("Off color (#RRGGBB)", text: $automation.offColor)
                Toggle("Enabled", isOn: $automation.enabled)
                TextField("Refresh interval (seconds)", value: $automation.interval, format: .number)
            }
            Section("Configuration") {
                switch automation.kind {
                case .ping:
                    TextField("Host", text: $automation.host); Toggle("Show threshold state", isOn: $automation.thresholdMode)
                    if automation.thresholdMode { TextField("Threshold (ms)", value: $automation.threshold, format: .number) }
                case .sites:
                    Text("URLs, one per line (up to six)"); TextEditor(text: $automation.sites).frame(height: 90).border(.quaternary)
                case .usb:
                    HStack { Text("Monitored devices"); Spacer(); Button("Scan USB Devices") { scanUSB() } }
                    if !usbError.isEmpty { Text(usbError).foregroundStyle(.red) }
                    if !(automation.devices.isEmpty) && (automation.selectedDevices ?? []).isEmpty {
                        Text("Previously configured names: \(automation.devices). Select devices below to use stable identifiers.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(usbChoices) { device in
                        Toggle(device.name + (availableUSB.contains(where: { $0.id == device.id }) ? "" : " (disconnected)"), isOn: Binding(
                            get: { (automation.selectedDevices ?? []).contains { $0.id == device.id } },
                            set: { enabled in
                                var selected = automation.selectedDevices ?? []
                                selected.removeAll { $0.id == device.id }
                                if enabled { selected.append(device) }
                                automation.selectedDevices = selected
                                automation.devices = ""
                            }))
                    }
                    if usbChoices.isEmpty && usbError.isEmpty { Text("No USB devices found. Connect a device and scan again.").foregroundStyle(.secondary) }
                case .notifications:
                    TextField("Dock app name", text: $automation.appName); Toggle("Show badge text", isOn: $automation.badgeCounter)
                    Button("Request Accessibility access") { let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary; _ = AXIsProcessTrustedWithOptions(options) }
                case .script:
                    HStack { TextField("Script path", text: $automation.scriptPath); Button("Choose…") { let panel = NSOpenPanel(); panel.canChooseDirectories = false; if panel.runModal() == .OK { automation.scriptPath = panel.url?.path ?? "" } } }
                    Button("Create with Claude or Codex…") { showAI = true }
                    Text("Scripts must print one JSON object containing text and/or icon within five seconds.").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack { Button("Delete", role: .destructive) { confirmDelete = true }; Spacer(); Button("Save & Refresh") { save() }.keyboardShortcut(.defaultAction) }
        }.formStyle(.grouped).onAppear { if automation.kind == .usb { scanUSB() } }.sheet(isPresented: $showAI) { AIView(path: $automation.scriptPath) }.confirmationDialog("Delete this automation?", isPresented: $confirmDelete) { Button("Delete", role: .destructive, action: delete) }
    }
    private var usbChoices: [USBDevice] {
        var choices = availableUSB
        for device in automation.selectedDevices ?? [] where !choices.contains(where: { $0.id == device.id }) { choices.append(device) }
        return choices
    }
    private func scanUSB() {
        Task {
            do { availableUSB = try await Task.detached { try USBScanner.scan() }.value; usbError = "" }
            catch { usbError = "Could not scan USB devices: \(error.localizedDescription)" }
        }
    }
}
struct AIView: View {
    @Environment(\.dismiss) var dismiss
    @Binding var path: String
    @State private var provider = "claude"
    @State private var prompt = ""
    @State private var script = ""
    @State private var status = ""
    @State private var working = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Create a script with AI").font(.title2.bold())
            Picker("CLI", selection: $provider) { Text("Claude").tag("claude"); Text("Codex").tag("codex") }.pickerStyle(.segmented)
            TextField("Describe what you want to monitor", text: $prompt)
            HStack { Button(working ? "Generating…" : "Generate") { generate() }.disabled(working || prompt.isEmpty); Text(status).foregroundStyle(.secondary).lineLimit(2) }
            Text("Review and edit the generated script before saving.").font(.caption)
            TextEditor(text: $script).font(.system(.body, design: .monospaced)).border(.quaternary)
            HStack { Button("Cancel") { dismiss() }; Spacer(); Button("Save Script…") { let panel = NSSavePanel(); panel.nameFieldStringValue = "hypertray-script.sh"; if panel.runModal() == .OK, let url = panel.url { do { try script.write(to: url, atomically: true, encoding: .utf8); path = url.path; dismiss() } catch { status = error.localizedDescription } } }.disabled(script.isEmpty) }
        }.padding(24).frame(width: 620, height: 500)
    }
    func generate() {
        working = true; status = "Running \(provider)…"
        let request = """
        Write a macOS bash script for HyperTray. It must exit within five seconds and print exactly one JSON object with optional string fields text (maximum 10 characters), icon (SF Symbol name), and icon_color (hex #RRGGBB). At least text or icon is required. Return only the script, starting with #!/bin/bash, no Markdown. Request: \(prompt)
        """
        let chosen = provider
        Task {
            do {
                let output = try await Task.detached {
                    // A login shell locates CLI installations configured in the user's PATH.
                    let command = chosen == "claude" ? "exec claude -p --tools ''" : "exec codex exec --skip-git-repo-check --sandbox read-only -"
                    return try runProcess("/bin/zsh", ["-lc", command], timeout: 180, input: request)
                }.value
                script = output.trimmingCharacters(in: .whitespacesAndNewlines); status = "Review the script before saving."
            } catch { status = error.localizedDescription }
            working = false
        }
    }
}
