import SwiftUI
import WebKit

/// Render the original Glaze logo, including its two independently animated lenses.
struct AnimatedLogo: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var lastReduceMotion: Bool?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let preferences = WKWebpagePreferences()
        preferences.allowsContentJavaScript = false
        configuration.defaultWebpagePreferences = preferences
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.underPageBackgroundColor = .clear
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard context.coordinator.lastReduceMotion != reduceMotion else { return }
        context.coordinator.lastReduceMotion = reduceMotion
        guard let url = Bundle.module.url(forResource: "hyper-logo-animated", withExtension: "svg"),
              let svg = try? String(contentsOf: url, encoding: .utf8) else { return }
        let motion = reduceMotion ? ".lens-large, .lens-small { animation: none !important; }" : ""
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; background: #0b0d15; }
        svg { display: block; width: 100%; height: 100%; } \(motion)</style></head><body>\(svg)</body></html>
        """
        view.loadHTMLString(html, baseURL: nil)
    }
}
