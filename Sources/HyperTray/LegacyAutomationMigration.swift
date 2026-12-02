import Foundation

/// Adds automations from the previous HyperTray store without replacing edits
/// already made in the native app. New items start paused so scripts cannot run
/// as a side effect of migration.
enum LegacyAutomationMigration {
    static var sourceFile: URL? {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directories = try? FileManager.default.contentsOfDirectory(
            at: support, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )
        // The previous edition's application support directory ends in this app ID.
        return directories?.first { $0.pathExtension == "5c8klvn1" }?
            .appendingPathComponent("hypertray-store.json")
    }

    @discardableResult
    static func importNewAutomations(from source: URL?, current: [Automation], into repository: ConfigurationRepository) throws -> (automations: [Automation], added: Int) {
        guard let source, FileManager.default.fileExists(atPath: source.path) else { return (current, 0) }

        let plan = try LegacyAutomationImport.parse(Data(contentsOf: source))
        let merged = LegacyAutomationImport.merge(existing: current, incoming: plan.automations, paused: true)
        guard merged.added > 0 else { return (current, 0) }

        try repository.save(merged.automations)
        return (merged.automations, merged.added)
    }
}
