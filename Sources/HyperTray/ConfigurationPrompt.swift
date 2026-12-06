import Foundation

enum ConfigurationPrompt {
    static func make(file: URL) -> String {
        var ping = Automation(kind: .ping)
        ping.name = "Example Ping"; ping.host = "1.1.1.1"
        var sites = Automation(kind: .sites)
        sites.name = "Example Uptime"; sites.sites = "https://example.com/"
        var usb = Automation(kind: .usb)
        usb.name = "Example USB"; usb.selectedDevices = []
        var script = Automation(kind: .script)
        script.name = "Example Script"
        script.scriptPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("HyperTrayScripts/status.sh").path
        let examples = (try? String(data: JSONEncoder.pretty.encode([ping, sites, usb, script]), encoding: .utf8)) ?? "[]"
        return """
        Help me configure HyperTray on this Mac. Ask what I want to monitor if my request is not yet clear.

        HyperTray reads and writes this JSON file:
        \(file.path)

        The file is a JSON array of automation objects, not a dictionary. It can be absent initially; treat that as an empty array. Preserve every existing object and its ID unless I explicitly ask you to change or remove it. Use a new unique UUID for each new automation. HyperTray watches this file and applies valid edits automatically.

        The following examples show the complete shape for each supported kind. Use these as templates, not as entries to add automatically. Set the values to match my request:
        \(examples)

        Field details:
        - kind is usb, ping, sites, or script. Do not create notification automations.
        - icon is a Lucide icon name in kebab-case; color and offColor are #RRGGBB. enabled controls whether the monitor runs.
        - ping: host is a hostname or IP, thresholdMode is a boolean and threshold is milliseconds. Numeric mode is thresholdMode=false.
        - sites: sites is a newline-separated string of up to six HTTP(S) URLs.
        - usb: selectedDevices is an array of objects with id and name, and optionally manufacturer. Use the IDs already known to HyperTray or ask me for them; do not invent device IDs.
        - script: scriptPath is an absolute path to a local bash script; interval is seconds, at least 30. Place new scripts in ~/HyperTrayScripts/ unless I specify another location. The script must finish within five seconds and print one JSON object to stdout with optional string fields text (at most 10 characters), icon (Lucide name), and icon_color (#RRGGBB or RGB); at least text or icon is required.
        - script output can also include "menu": {"text":"A longer message","items":[{"title":"First row","detail":"Optional details","icon":"clock"}]}. Menu text and rows are optional. Each row requires title and supports optional detail, Lucide icon, and ISO 8601 timestamp. Use at most 30 rows in display order.
        - Keep all other fields from the relevant template. Preserve existing fields when modifying an automation.

        To update safely, create the parent directory if needed, acquire an exclusive flock on .automations.lock in the same directory, then read the latest file while holding the lock. Write valid UTF-8 JSON to a temporary file in that directory and atomically replace automations.json before releasing the lock. Do not discard or overwrite concurrent edits. If the existing JSON is invalid, stop and report the problem rather than replacing it. Explain what you changed and where any script was saved.

        My request: 
        """
    }
}
