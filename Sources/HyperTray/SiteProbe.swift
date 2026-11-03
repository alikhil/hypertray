import Foundation

struct SiteProbeResult {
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

/// Stops the transfer when URLSession delivers the response; the body is not downloaded in full.
final class HeaderProbe: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Int?, Never>?
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var finished = false
    private let configuration: URLSessionConfiguration

    init(configuration: URLSessionConfiguration = .ephemeral) {
        self.configuration = configuration
        super.init()
    }

    func fetch(_ request: URLRequest) async -> Int? {
        await withTaskCancellationHandler(operation: {
            await withCheckedContinuation { continuation in
                lock.lock()
                guard !finished else { lock.unlock(); continuation.resume(returning: nil); return }
                self.continuation = continuation
                configuration.timeoutIntervalForRequest = 8
                configuration.timeoutIntervalForResource = 8
                let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
                let task = session.dataTask(with: request)
                self.session = session
                self.task = task
                lock.unlock()
                task.resume()
            }
        }, onCancel: { self.finish(nil) })
    }

    @objc(URLSession:dataTask:didReceiveResponse:completionHandler:) func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        completionHandler(.cancel)
        finish((response as? HTTPURLResponse)?.statusCode)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finish(nil)
    }

    private func finish(_ code: Int?) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        let session = self.session
        self.session = nil
        let task = self.task
        self.task = nil
        lock.unlock()
        task?.cancel()
        session?.invalidateAndCancel()
        continuation?.resume(returning: code)
    }
}
