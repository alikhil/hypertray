import AppKit
import SwiftUI

/// The same Lucide 0.542.0 icon nodes used by the Glaze app, including aliases.
enum Lucide {
    private static let nodes: [String: String] = {
        guard let url = Bundle.module.url(forResource: "lucide", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let result = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return result
    }()
    static let names = nodes.keys.sorted()
    private static let imageCache = NSCache<NSString, NSImage>()
    static func search(_ query: String) -> [String] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? names : names.filter { $0.localizedCaseInsensitiveContains(value) }
    }
    private static let oldSymbols = ["cable.connector": "usb", "network": "waves"]
    static func canonical(_ name: String) -> String { oldSymbols[name] ?? name }
    static func image(_ name: String) -> NSImage? {
        let key = canonical(name) as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        guard let body = nodes[key as String] else { return nil }
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="black" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">\(body)</svg>
        """
        let image = NSImage(data: Data(svg.utf8))
        image?.isTemplate = true
        if let image { imageCache.setObject(image, forKey: key) }
        return image
    }

    /// Status items need a real coloured image; template tinting can also affect
    /// the adjacent title and is not reliable against the menu bar's appearance.
    static func statusImage(_ name: String, color: NSColor?) -> NSImage? {
        guard let source = image(name) else { return nil }
        guard let color else { return source }
        let size = NSSize(width: 20, height: 20)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            let inset = rect.width * (1.5 / 18)
            source.draw(in: rect.insetBy(dx: inset, dy: inset), from: .zero, operation: .sourceOver, fraction: 1)
            color.setFill()
            rect.fill(using: .sourceIn)
            context.endTransparencyLayer()
            return true
        }
        image.isTemplate = false
        return image
    }
}
struct Glyph: View {
    let name: String
    var size: CGFloat = 18
    var body: some View {
        Group {
            if let image = Lucide.image(name) { Image(nsImage: image).resizable().renderingMode(.template).aspectRatio(contentMode: .fit) }
            else { Image(nsImage: Lucide.image("circle") ?? NSImage()).resizable().renderingMode(.template).aspectRatio(contentMode: .fit) }
        }.frame(width: size, height: size).accessibilityLabel(name)
    }
}
