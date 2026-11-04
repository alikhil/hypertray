import Foundation
import Darwin

/// Prevents a failed read or an external edit from being overwritten by a later save.
final class ConfigurationRepository {
    let file: URL
    private var lastRead: Data?
    private var loaded = false

    init(file: URL) { self.file = file }

    func load() throws -> [Automation] {
        loaded = false
        let data = try readFile()
        let automations = try decode(data)
        lastRead = data
        loaded = true
        return automations
    }

    /// Keep the last good snapshot if another process is still writing invalid JSON.
    func loadIfChanged() throws -> [Automation]? {
        let data = try readFile()
        guard !loaded || data != lastRead else { return nil }
        let automations = try decode(data)
        lastRead = data
        loaded = true
        return automations
    }

    private func decode(_ data: Data?) throws -> [Automation] {
        let values = try data.map { try JSONDecoder().decode([Automation].self, from: $0) } ?? []
        guard Set(values.map(\.id)).count == values.count else { throw error("Automation IDs must be unique.") }
        return values
    }

    func save(_ automations: [Automation]) throws {
        guard loaded else { throw error("The existing configuration could not be read. Repair it and restart HyperTray before saving.") }
        let data = try JSONEncoder.pretty.encode(automations)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let lockURL = file.deletingLastPathComponent().appendingPathComponent(".automations.lock")
        let descriptor = open(lockURL.path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { flock(descriptor, LOCK_UN) }
        guard try readFile() == lastRead else { throw error("The configuration changed outside this app. Restart HyperTray to reload it before saving.") }
        try data.write(to: file, options: .atomic)
        lastRead = data
    }

    private func readFile() throws -> Data? {
        do { return try Data(contentsOf: file) }
        catch {
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && (nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError) { return nil }
            if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ENOENT) { return nil }
            throw error
        }
    }
    private func error(_ description: String) -> NSError {
        NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: description])
    }
}
