import SwiftUI
import AppKit

@MainActor final class Store: ObservableObject {
    @Published var automations: [Automation] = []
    @Published var results: [UUID: ResultState] = [:]
    @Published var history = History()
    @Published var selected: UUID?
    @Published var message = ""
    private var items: [UUID: NSStatusItem] = [:]
    private var popoverHandlers: [UUID: StatusPopoverHandler] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var scheduled: [UUID: Automation] = [:]
    private var retiring: [UUID: Task<Void, Never>] = [:]
    private var retirementTokens: [UUID: UUID] = [:]
    private let file: URL
    init() {
        let dir = ProcessInfo.processInfo.environment["HYPERTRAY_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HyperTray", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("automations.json")
        if let data = try? Data(contentsOf: file) { do { automations = try JSONDecoder().decode([Automation].self, from: data) } catch { message = "Could not read saved automations: \(error.localizedDescription)" } }
        selected = automations.first?.id
        refresh()
    }
    func save() {
        do { try JSONEncoder.pretty.encode(automations).write(to: file, options: .atomic); message = "" } catch { message = "Could not save: \(error.localizedDescription)" }
        refresh()
    }
    func importGlaze(_ incoming: [Automation], paused: Bool) throws -> (added: Int, skipped: Int) {
        let merged = GlazeImport.merge(existing: automations, incoming: incoming, paused: paused)
        guard merged.added > 0 else { return (0, merged.skipped) }
        // Commit to disk first so an error cannot leave the UI and persisted store out of sync.
        try JSONEncoder.pretty.encode(merged.automations).write(to: file, options: .atomic)
        automations = merged.automations
        refresh()
        return (merged.added, merged.skipped)
    }
    func delete(_ id: UUID) { automations.removeAll { $0.id == id }; selected = automations.first?.id; save() }
    func refresh() {
        var desired: [UUID: Automation] = [:]
        for automation in automations where automation.enabled { desired[automation.id] = automation }
        let diff = ScheduleDiff(current: scheduled, desired: desired)
        for id in diff.removed.union(diff.changed) {
            retireMonitor(id)
            popoverHandlers.removeValue(forKey: id)?.popover.close()
            if let item = items.removeValue(forKey: id) { NSStatusBar.system.removeStatusItem(item) }
            results.removeValue(forKey: id)
            scheduled.removeValue(forKey: id)
        }
        for automation in automations where diff.changed.contains(automation.id) && desired[automation.id] != nil {
            let id = automation.id
            // A duplicate ID in a damaged store cannot start two monitors.
            guard scheduled[id] == nil, desired[id] == automation else { continue }
            scheduled[id] = automation
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength); items[id] = item
            if automation.kind == .ping || automation.kind == .sites || automation.kind == .usb {
                let handler = StatusPopoverHandler(store: self, id: id)
                popoverHandlers[id] = handler
                item.button?.target = handler; item.button?.action = #selector(StatusPopoverHandler.toggle(_:))
            }
            update(automation, ResultState())
            let previous = retiring.removeValue(forKey: id)
            retirementTokens.removeValue(forKey: id)
            tasks[id] = Task { [weak self] in
                // Let the old check stop before running its replacement.
                if let previous { await previous.value }
                while !Task.isCancelled {
                    let started = ProcessInfo.processInfo.systemUptime
                    let worker = Task.detached { await Monitor.check(automation) }
                    let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
                    guard !Task.isCancelled, let self else { return }
                    self.results[id] = result
                    if automation.kind == .ping { self.history.recordPing(host: automation.host, milliseconds: result.pingMilliseconds) }
                    if automation.kind == .sites { self.history.recordSites(result.siteChecks) }
                    self.update(automation, result)
                    let elapsed = ProcessInfo.processInfo.systemUptime - started
                    let delay = ScheduleDiff.delay(interval: automation.interval, kind: automation.kind, elapsed: elapsed)
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
        }
    }
    private func retireMonitor(_ id: UUID) {
        guard let task = tasks.removeValue(forKey: id) else { return }
        task.cancel()
        retiring[id] = task
        let token = UUID()
        retirementTokens[id] = token
        Task { [weak self] in
            await task.value
            guard let self, self.retirementTokens[id] == token else { return }
            self.retiring.removeValue(forKey: id)
            self.retirementTokens.removeValue(forKey: id)
        }
    }
    func update(_ a: Automation, _ result: ResultState) {
        guard let item = items[a.id], let button = item.button else { return }
        let presentation = TrayPresentation.make(automation: a, result: result)
        let symbol = presentation.icon.flatMap { Lucide.image($0) }
        symbol?.isTemplate = true
        button.image = symbol
        button.contentTintColor = presentation.tint.map { NSColor(hex: $0) }
        button.title = presentation.title.isEmpty ? "" : (symbol == nil ? presentation.title : " " + presentation.title)
        guard a.kind != .ping && a.kind != .sites && a.kind != .usb else { return }
        let menu = NSMenu(); let title = NSMenuItem(title: a.name, action: nil, keyEquivalent: ""); title.isEnabled = false; menu.addItem(title)
        for line in result.detail.components(separatedBy: .newlines) { let row = NSMenuItem(title: line, action: nil, keyEquivalent: ""); row.isEnabled = false; menu.addItem(row) }
        menu.addItem(.separator()); let open = NSMenuItem(title: "Open HyperTray", action: #selector(AppDelegate.showWindow), keyEquivalent: ""); open.target = NSApp.delegate; menu.addItem(open)
        item.menu = menu
    }
}
extension JSONEncoder { static var pretty: JSONEncoder { let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; return encoder } }
extension NSColor { convenience init(hex: String) { let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")); let n = UInt64(s, radix: 16) ?? 0x8e8e93; self.init(srgbRed: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255, blue: CGFloat(n & 255)/255, alpha: 1) } }

@main struct HyperTrayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var store = Store()
    var body: some Scene { WindowGroup("HyperTray") { MainView().environmentObject(store).frame(minWidth: 760, minHeight: 520) }.commands { CommandGroup(replacing: .newItem) {} } }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    @objc func showWindow() { NSApp.activate(ignoringOtherApps: true); NSApp.windows.first?.makeKeyAndOrderFront(nil) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { if !flag { showWindow() }; return true }
}

@MainActor final class StatusPopoverHandler: NSObject {
    let popover = NSPopover()
    init(store: Store, id: UUID) {
        super.init()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: StatusPopover(id: id).environmentObject(store))
    }
    @objc func toggle(_ sender: NSStatusBarButton) {
        if popover.isShown { popover.performClose(sender) }
        else { popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY) }
    }
}
