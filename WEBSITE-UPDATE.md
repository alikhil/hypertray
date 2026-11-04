# Website update for the native macOS release

Keep the current visual design and HyperTray artwork. Update the product claims and install links before announcing the native app. The deployed page currently promotes Glaze AI, Glaze Store, and configuration without files; those describe the Glaze edition, not this Swift app.

## Replace the product copy

### Hero

**Your Mac's menu bar, at a glance.**

HyperTray is a native macOS app for monitoring USB devices, ping, websites, and scheduled scripts from your menu bar. Configure automations in the app or edit a local JSON file with the coding assistant you already use.

Primary button: **Download for macOS** — link to `https://github.com/alikhil/hypertray/releases/latest` only after the repository is public and a signed, notarized release is published.

Secondary button: **View on GitHub** — link to `https://github.com/alikhil/hypertray` after the repository is public.

Before a public release is available, use a non-download CTA such as **Coming soon**. Do not link users to the private repository or a Glaze install.

### Features

- **USB devices:** See whether selected cameras, microphones, and other USB devices are connected.
- **Ping:** Keep latency and recent response history visible in the menu bar.
- **Website monitoring:** Check configured HTTP(S) URLs and see availability from the menu bar.
- **Script output:** Run a local shell script on a schedule and display its short JSON output.
- **Your setup, your files:** HyperTray stores automations in `~/Library/Application Support/HyperTray/automations.json`, watches for edits, and reloads valid changes. Use **Copy setup prompt** to give an assistant the format and file location.

### How it works

1. Add a USB, Ping, Website, or Script automation in HyperTray.
2. Choose its name, icon, colors, and schedule, then save it.
3. HyperTray writes the configuration locally and updates the menu bar. To make changes with Claude Code, Codex, or another assistant, copy the setup prompt and ask it to edit the configuration file.

### Download and compatibility

**Requires macOS 13 or later.** Download the ZIP from GitHub Releases, open it, and move HyperTray to Applications. This wording is ready only after Developer ID signing and Apple notarization are in place; until then, do not promise that Gatekeeper will open the download without a warning.

### Privacy

HyperTray stores automation settings and monitoring history on your Mac. It has no account service or analytics. Ping and website checks connect to the hosts you configure; scripts run locally with your macOS user permissions. Automatic update checks use GitHub Releases.

## Remove or rewrite Glaze-specific content

- Remove Glaze Store, Glaze AI, and “built on Glaze” install language and buttons.
- Remove claims that setup requires no files or code; configuration is intentionally file-based and scripts are supported.
- Remove the AI automation creation flow and its screenshots.
- Remove roadmap promises for calendar, Bluetooth, VPN, and focus modes unless those features ship in the native app.
- Replace demo-only values and screenshots with captures of the shipped Swift app. Label any illustrative data clearly.
- Keep Lucy Skyce's logo credit and preserve the logo's separate usage rights.
- Keep the Script API documentation only if it matches the native app's current JSON output contract.

## Publish checklist

- [ ] Update the site source and preview the responsive page.
- [ ] Confirm every screenshot and feature matches the shipped app.
- [ ] Publish the repository and a signed, notarized GitHub Release.
- [ ] Enable the download and GitHub buttons and verify both links in a private browser session.
- [ ] Verify the About panel, README, and site show the same author, product name, and source/license links.
