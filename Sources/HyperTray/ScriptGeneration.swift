import Foundation

enum ScriptGeneration {
    static let instructions = """
    Write a macOS bash script for HyperTray. It must exit within five seconds and print exactly one JSON object with optional string fields text (maximum 10 characters), icon (Lucide icon name, in kebab-case), and icon_color (hex #RRGGBB). At least text or icon is required. Return only the complete script, starting with #!/bin/bash, no Markdown.
    """

    static func request(description: String, currentScript: String? = nil) -> String {
        let task: String
        if let currentScript, !currentScript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            task = "Update the script below according to the requested change. Return the complete updated script.\n\nCurrent script:\n\(currentScript)\n\nRequested change: \(description)"
        } else {
            task = "Request: \(description)"
        }
        return instructions + "\n\n" + task
    }

    static func cleanOutput(_ response: String) throws -> String {
        var text = response.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```"), let firstLine = text.firstIndex(of: "\n") {
            text = String(text[text.index(after: firstLine)...])
            if let closing = text.range(of: "```", options: .backwards), text[closing.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                text = String(text[..<closing.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !text.isEmpty else {
            throw NSError(domain: "HyperTray", code: 1, userInfo: [NSLocalizedDescriptionKey: "The CLI returned an empty response."])
        }
        return text
    }
}
