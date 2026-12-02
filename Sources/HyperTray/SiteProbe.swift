import Foundation
import Darwin

struct SiteProbeResult: Sendable {
    let check: SiteCheck
    let detail: String
}

enum SiteProbe {
    typealias Fetch = @Sendable (URLRequest) async -> Int?

    static func check(_ entries: [String], fetch: @escaping Fetch = { await HeaderProbe().fetch($0) }) async -> [SiteProbeResult] {
        await withTaskGroup(of: (Int, SiteProbeResult).self, returning: [SiteProbeResult].self) { group in
            for (index, entry) in entries.enumerated() {
                group.addTask {
                    let value = entry.contains("://") ? entry : "https://" + entry
                    guard let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
                        return (index, SiteProbeResult(check: SiteCheck(url: entry, ok: false), detail: "\(entry): invalid URL"))
                    }
                    var request = URLRequest(url: url)
                    request.httpMethod = "GET"
                    request.timeoutInterval = 8
                    request.setValue("HyperTray/1.0 (availability check)", forHTTPHeaderField: "User-Agent")
                    guard let code = await fetch(request) else {
                        return (index, SiteProbeResult(check: SiteCheck(url: entry, ok: false), detail: "\(entry): unavailable"))
                    }
                    return (index, SiteProbeResult(check: SiteCheck(url: entry, ok: (200..<400).contains(code)), detail: "\(entry): \(code)"))
                }
            }
            var completed: [(Int, SiteProbeResult)] = []
            for await result in group { completed.append(result) }
            return completed.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }
}

/// Reads response headers from the system curl process without waiting for a body.
final class HeaderProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func fetch(_ request: URLRequest) async -> Int? {
        await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(returning: self.run(request))
                }
            }
        }, onCancel: {
            self.lock.lock(); self.cancelled = true; self.lock.unlock()
        })
    }
    private var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }; return cancelled
    }
    private func run(_ request: URLRequest) -> Int? {
        guard !isCancelled, let url = request.url else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = ["--disable", "--silent", "--show-error", "--no-buffer", "--location", "--max-time", "8", "--max-redirs", "20", "--proto", "=http,https", "--proto-redir", "=http,https", "--suppress-connect-headers", "--user-agent", "HyperTray/1.0 (availability check)", "--dump-header", "-", "--output", "/dev/null", "--url", url.absoluteString]
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let reader = output.fileHandleForReading
        try? output.fileHandleForWriting.close()
        let descriptor = reader.fileDescriptor
        let flags = fcntl(descriptor, F_GETFL)
        guard flags >= 0, fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0 else {
            if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            try? reader.close()
            return nil
        }
        defer {
            if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            try? reader.close()
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 8.5
        var parser = HTTPHeaderParser()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while !isCancelled && ProcessInfo.processInfo.systemUptime < deadline {
            let count = read(descriptor, &buffer, buffer.count)
            if count > 0 {
                if let code = parser.append(Data(buffer.prefix(count))) { return code }
                if parser.exceededLimit { return nil }
            } else if count == 0 {
                break
            } else if errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR {
                break
            } else {
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        return nil
    }
}

/// Ignores interim and followed redirect responses and returns the final status.
struct HTTPHeaderParser {
    private var pending = Data()
    private(set) var exceededLimit = false
    mutating func append(_ bytes: Data) -> Int? {
        pending.append(bytes)
        if pending.count > 1_048_576 { exceededLimit = true; return nil }
        while let end = pending.range(of: Data("\r\n\r\n".utf8)) ?? pending.range(of: Data("\n\n".utf8)) {
            let block = String(decoding: pending[..<end.lowerBound], as: UTF8.self)
            pending.removeSubrange(..<end.upperBound)
            let lines = block.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard let first = lines.first, first.uppercased().hasPrefix("HTTP/"),
                  let status = first.split(whereSeparator: { $0.isWhitespace }).dropFirst().first.flatMap({ Int($0) }) else { continue }
            if (100..<200).contains(status) { continue }
            let location = lines.dropFirst().contains { $0.lowercased().hasPrefix("location:") && !$0.dropFirst("location:".count).trimmingCharacters(in: .whitespaces).isEmpty }
            if [301, 302, 303, 307, 308].contains(status) && location { continue }
            return status
        }
        return nil
    }
}
