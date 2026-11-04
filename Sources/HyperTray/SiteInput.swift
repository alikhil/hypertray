import Foundation

struct SiteRow: Identifiable {
    let id = UUID()
    var value: String
}

enum SiteInput {
    static let maximum = 6

    static func displayLabel(_ value: String) -> String {
        guard let components = URLComponents(string: value), let host = components.host else { return value }
        let renderedHost = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        let port = components.port.map { ":\($0)" } ?? ""
        let path = components.percentEncodedPath == "/" ? "" : components.percentEncodedPath
        return renderedHost + port + path
    }

    static func normalize(_ values: [String]) throws -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
            guard var components = URLComponents(string: candidate),
                  let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  let host = components.host, !host.isEmpty,
                  host.contains(where: { $0.isLetter || $0.isNumber || $0 == ":" }),
                  !host.contains(where: { $0.isWhitespace }),
                  components.url != nil else {
                throw NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: "Enter a valid HTTP or HTTPS URL: \(trimmed)"])
            }
            components.scheme = scheme
            if components.path.isEmpty { components.path = "/" }
            guard let url = components.url?.absoluteString else {
                throw NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: "Enter a valid URL: \(trimmed)"])
            }
            if seen.insert(url).inserted { result.append(url) }
            guard result.count <= maximum else {
                throw NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: "Choose at most six websites."])
            }
        }
        return result
    }
}
