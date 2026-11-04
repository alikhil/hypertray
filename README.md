# HyperTray

A native macOS menu-bar automation app, rewritten in Swift and SwiftUI from HyperTray for Glaze. Add independent menu-bar items for USB devices, ping latency, website availability, or scheduled shell scripts. Automations and settings are stored locally in `~/Library/Application Support/HyperTray/automations.json`.

## Build and run

Requires macOS 13 or later and Xcode command-line tools with Swift 5.9 or later.

```sh
./scripts/build-app.sh
open .build-app/HyperTray.app
swift test
```

Use **HyperTray → Settings** to choose the appearance or request launch at login. macOS may require a signed app and approval in Login Items for launch at login. The app stays running when its window is closed. Reopen it from the Dock, or choose **Open HyperTray** from an automation's menu. Quit using the HyperTray menu. The build is ad-hoc signed by default; set `HYPERTRAY_SIGN_IDENTITY` to a valid Apple Development signing identity for a stable signature. Local macOS security settings may require approval on first launch.

## Automations

Create an automation in the sidebar, configure it, then choose **Save**. Each enabled automation has its own status item; click it to see details. Ping popovers show a 15-minute graph and site popovers show sample-based availability over the last 24 hours. History is held in memory and resets when the app quits. The refresh interval is at least 30 seconds for scripts and 4 seconds for other monitors. USB monitors let you select devices from the IORegistry and track their serial number or bus location. Existing legacy Dock Badge automations remain readable and require Accessibility and Automation permissions. Site monitors support up to six HTTP(S) URLs and use the macOS system curl for concurrent checks with an eight-second timeout.

A script is run with `/bin/bash` and must exit within five seconds, printing one JSON object with `text` and/or `icon`. `text` is capped at 10 characters; `icon` is a Lucide icon name; `icon_color` accepts hex or RGB color values. For example:

```bash
#!/bin/bash
printf '{"text":"%s","icon":"cloud-sun"}\n' '21 °C'
```

Scripts run with your user account's permissions. Review scripts before saving and enabling them. The app bundles Lucide 0.542.0, matching the original Glaze icon library. This version keeps its own configuration. To bring over existing settings, choose **Import from Glaze…**, select the original `hypertray-store.json`, and review the list. Existing IDs are skipped and imports are paused by default; script paths are referenced rather than copied.

## AI script generation

Install and authenticate either the `claude` or `codex` CLI separately. Their executables must be available on the login shell's PATH. Choose the provider, describe the script, generate it, and review/edit the result before saving. You can also load an existing script and ask the CLI to revise it; revisions remain in the editor until you save them. Codex runs in read-only sandbox mode; Claude is launched without tools. The selected CLI sends the prompt to its configured provider and uses that CLI's own authentication and billing. Generated scripts are never executed until you save the automation.
