import SwiftUI

struct StatusPopover: View {
    @EnvironmentObject var store: Store
    let id: UUID
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let automation = store.automations.first(where: { $0.id == id }) {
                Text(automation.name).font(.headline)
                if automation.kind == .ping {
                    let samples = store.history.pingSamples(host: automation.host)
                    Text(store.results[id]?.detail ?? automation.host).font(.caption).foregroundStyle(.secondary)
                    PingDetails(samples: samples, color: Color(nsColor: NSColor(hex: automation.color)), threshold: automation.thresholdMode ? automation.threshold : nil)
                } else if automation.kind == .usb {
                    let checks = store.results[id]?.deviceChecks ?? []
                    Text(store.results[id]?.summary ?? store.results[id]?.detail ?? "No devices selected").font(.caption).foregroundStyle(.secondary)
                    ForEach(checks) { device in
                        HStack { Circle().fill(device.connected ? .green : .gray).frame(width: 8, height: 8); Text(device.name).lineLimit(1); Spacer(); Text(device.connected ? "Connected" : "Disconnected").foregroundStyle(.secondary) }.font(.callout)
                    }
                } else {
                    let checks = store.results[id]?.siteChecks ?? []
                    Text(checks.isEmpty ? (store.results[id]?.detail ?? "No sites added") : "\(checks.filter(\.ok).count)/\(checks.count) up · last 24h")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(checks) { check in
                        HStack {
                            Circle().fill(check.ok ? .green : .red).frame(width: 8, height: 8)
                            Text(check.url).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text(store.history.availability(url: check.url).map { String(format: "%.1f%%", $0) } ?? "—").monospacedDigit().foregroundStyle(.secondary)
                        }.font(.callout)
                    }
                }
                Divider()
                Button("Open HyperTray") { (NSApp.delegate as? AppDelegate)?.showWindow() }.buttonStyle(.link)
            } else { Text("Automation not found") }
        }.padding(16).frame(width: 320, alignment: .leading)
    }
 }
struct PingDetails: View {
    let samples: [PingSample]
    let color: Color
    let threshold: Double?
    var body: some View {
        let values = samples.compactMap(\.milliseconds)
        VStack(alignment: .leading, spacing: 10) {
            PingChart(samples: samples, color: color, threshold: threshold).frame(height: 100)
            HStack {
                metric("Now", samples.last?.milliseconds)
                metric("Min", values.min())
                metric("Avg", values.isEmpty ? nil : values.reduce(0, +) / Double(values.count))
                metric("Max", values.max())
            }
            Text("Last 15 minutes · gaps indicate missed replies").font(.caption2).foregroundStyle(.secondary)
        }
    }
    private func metric(_ title: String, _ value: Double?) -> some View {
        VStack(alignment: .leading) {
            Text(title).foregroundStyle(.secondary)
            Text(value.map { String(format: "%.0f ms", $0) } ?? "—").monospacedDigit()
        }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PingChart: View {
    let samples: [PingSample]
    let color: Color
    let threshold: Double?
    var body: some View {
        Canvas { context, size in
            let values = samples.compactMap(\.milliseconds)
            guard let maximum = values.max(), !samples.isEmpty else { return }
            let ceiling = max(1, maximum, threshold ?? 0) * 1.1
            if let threshold {
                var line = Path(); let y = size.height * (1 - threshold / ceiling)
                line.move(to: CGPoint(x: 0, y: y)); line.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(line, with: .color(.secondary.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            let start = Date().addingTimeInterval(-900).timeIntervalSince1970
            var path = Path(); var started = false
            for sample in samples {
                guard let value = sample.milliseconds else { started = false; continue }
                let point = CGPoint(x: max(0, min(size.width, size.width * (sample.time.timeIntervalSince1970 - start) / 900)), y: size.height * (1 - value / ceiling))
                if started { path.addLine(to: point) } else { path.move(to: point); started = true }
            }
            context.stroke(path, with: .color(color), lineWidth: 2)
        }.background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel("Ping latency over the last 15 minutes")
    }
}
