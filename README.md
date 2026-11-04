# HyperTray

A native macOS menu-bar automation app, rewritten in Swift and SwiftUI from HyperTray for Glaze. Add independent menu-bar items for USB devices, ping latency, website availability, or scheduled shell scripts. Automations are stored locally in `~/Library/Application Support/HyperTray/automations.json`.

Made by [Alik Khilazhev](https://alikhil.dev/). Visit [hypertray.app](https://hypertray.app/) or browse the [source repository](https://github.com/alikhil/hypertray). The source code is licensed under [MIT](LICENSE). The logo was designed by [Lucy Skyce](https://www.behance.net/lucyskyce); the bundled Lucide icon set keeps its own license and attribution in [`LUCIDE-LICENSE.txt`](Sources/HyperTray/Resources/LUCIDE-LICENSE.txt).

Public downloads will be published on [GitHub Releases](https://github.com/alikhil/hypertray/releases) after Developer ID signing and notarization are configured. Local builds are for development and are ad-hoc signed by default.

## Build and run

Requires macOS 13 or later and Xcode command-line tools with Swift 5.9 or later.

```sh
./scripts/build-app.sh
open .build-app/HyperTray.app
swift test
```

Use **HyperTray → Settings** to choose the appearance or request launch at login. macOS may require a signed app and approval in Login Items for launch at login. The app stays running when its window is closed. Reopen it from the Dock, or choose **Open HyperTray** from an automation's menu. Quit using the HyperTray menu. The build is ad-hoc signed by default; set `HYPERTRAY_SIGN_IDENTITY` to a valid Apple Development signing identity for a stable signature. Local macOS security settings may require approval on first launch.

## Releases and automatic updates

HyperTray uses [Sparkle](https://sparkle-project.org/) for updates. It checks the appcast attached to the latest GitHub Release; the updater's public Ed25519 key is in `Info.plist`, while the corresponding private key stays in the local macOS Keychain. The repository must be public for downloads and update checks to work for everyone.

To prepare a release, create a Markdown release-notes file and run:

```sh
HYPERTRAY_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
HYPERTRAY_NOTARY_PROFILE="HyperTrayNotary" \
./scripts/publish-release.sh 1.0.0 path/to/release-notes.md
```

The script signs and notarizes the app, creates a Sparkle-signed update feed, and uploads the archive and feed as a **draft** GitHub Release. Review and publish that draft after the repository is public. Do not put the Sparkle private key or Apple credentials in the repository. The notary profile must be stored in Keychain with `xcrun notarytool store-credentials`.

Public distribution requires an Apple **Developer ID Application** certificate and notarization. An Apple Development certificate is suitable for local development but does not replace Developer ID signing for downloads outside the Mac App Store. See [Apple's notarization requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

## Automations

Choose an automation type on the main screen, configure it, then choose **Save**. Each enabled automation has its own status item; click it to see details. Ping popovers show a 15-minute graph and site popovers show sample-based availability over the last 24 hours. History is held in memory and resets when the app quits. The refresh interval is at least 30 seconds for scripts and 4 seconds for other monitors. USB monitors let you select devices from the IORegistry and track their serial number or bus location. Existing legacy Dock Badge automations remain readable and require Accessibility and Automation permissions. Site monitors support up to six HTTP(S) URLs and use the macOS system curl for concurrent checks with an eight-second timeout.

A script is run with `/bin/bash` and must exit within five seconds, printing one JSON object with `text` and/or `icon`. `text` is capped at 10 characters; `icon` is a Lucide icon name; `icon_color` accepts hex or RGB color values. For example:

```bash
#!/bin/bash
printf '{"text":"%s","icon":"cloud-sun"}\n' '21 °C'
```

Scripts run with your user account's permissions. Review scripts before saving and enabling them. The app bundles Lucide 0.542.0, matching the original Glaze icon library. This version keeps its own configuration. To bring over existing settings, choose **Import from Glaze…**, select the original `hypertray-store.json`, and review the list. Existing IDs are skipped and imports are paused by default; script paths are referenced rather than copied.

## Privacy and network use

HyperTray stores automation settings and monitoring history on your Mac. It does not include analytics or an account service. Ping and website monitors make network requests to the hosts you configure; custom scripts run locally with your user account's permissions. The update service will check GitHub Releases for new versions once public distribution is enabled.

## File-based configuration

Automations created or edited in the app are written to `~/Library/Application Support/HyperTray/automations.json`. The file contains a JSON array, and the app checks for external changes about once a second. Valid changes are applied without restarting. Invalid JSON and duplicate IDs leave the last valid configuration active until the file is corrected. If an automation changes externally while its editor is open, reopen it before saving to avoid overwriting the external edit.

Choose **Copy setup prompt** and paste it into Codex, Claude, or another assistant, followed by what you want to monitor. The prompt includes the actual configuration path, complete examples for all four automation types, the script output format, and instructions for preserving existing entries and writing atomically. HyperTray does not invoke a CLI or transmit the prompt itself.

Writers should acquire an exclusive `flock` on `.automations.lock` in the same directory, read the latest file under that lock, and atomically replace the JSON file. They should preserve existing IDs and unrelated entries. External writers that do not follow this protocol can race with other writers. Setting an automation to `enabled: true` starts it when the app reloads the file, including running a script at its configured path.
