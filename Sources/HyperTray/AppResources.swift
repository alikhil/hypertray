import Foundation

enum AppResources {
    private static let bundle: Bundle? = {
        let main = Bundle.main
        guard main.bundleURL.pathExtension == "app" else {
            return Bundle.module
        }

        // The release script embeds the SwiftPM bundle in Contents/Resources.
        // Some SwiftPM versions only look at the root of the app bundle.
        return main.resourceURL
            .map { $0.appendingPathComponent("HyperTray_HyperTray.bundle", isDirectory: true) }
            .flatMap { Bundle(url: $0) }
    }()

    static func url(forResource name: String, withExtension ext: String) -> URL? {
        bundle?.url(forResource: name, withExtension: ext)
    }
}
