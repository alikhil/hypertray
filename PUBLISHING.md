# Publishing HyperTray

The repository is intentionally private until the maintainer is ready to make it public. The appcast is configured to use:

`https://github.com/alikhil/hypertray/releases/latest/download/appcast.xml`

That feed and its release assets are publicly readable only after the repository is public.

## Before the first public release

- Confirm the repository description, homepage, topics, and visibility.
- Update [hypertray.app](https://hypertray.app/) using the prepared [website copy and release checklist](WEBSITE-UPDATE.md). The deployed page still describes the Glaze Store installation and Glaze AI workflow; this Swift app is standalone and stores its configuration in a local JSON file.
- Join the Apple Developer Program and create a **Developer ID Application** certificate. An Apple Development certificate is present on the build Mac, but it is not the distribution identity required by Apple's notarization service.
- Configure a `notarytool` credential profile in the build Mac's Keychain. The release script expects its name in `HYPERTRAY_NOTARY_PROFILE`.
- Keep the Sparkle Ed25519 private key in the build Mac's login Keychain. The app contains only the matching public key. Do not export the private key to GitHub or commit it.
- Review the MIT license and third-party notices before changing repository visibility.

## Prepare a release

1. Update `VERSION` and prepare a Markdown file containing the release notes.
2. Commit the release and set `HYPERTRAY_SIGN_IDENTITY` to the Developer ID Application identity shown by Keychain Access or `security find-identity -v -p codesigning`.
3. Run `scripts/publish-release.sh VERSION path/to/release-notes.md`.
4. The script builds the app, enables the hardened runtime, signs it, submits it to Apple for notarization, staples the ticket, packages the app, and generates a Sparkle-signed appcast using the private key in Keychain.
5. The script uploads the ZIP, release notes, and `appcast.xml` to a **draft** GitHub Release. Review the draft, then publish it on GitHub. Do not publish while the repository is private if the release is intended for general users.

The feed keeps the newest update at GitHub's stable `releases/latest/download/appcast.xml` URL. Sparkle verifies the update archive with Ed25519; macOS Gatekeeper checks the Developer ID signature and notarization ticket.

## Verify the first release

- Download the published ZIP in a fresh macOS user account and confirm Gatekeeper accepts it without manual quarantine overrides.
- Install the release and use **HyperTray → Check for Updates…** to confirm the feed reports the current version.
- Publish a higher `CFBundleVersion`, install the older signed release, and confirm Sparkle downloads and applies the update.
- Check the notarization result and appcast asset on the published GitHub Release.
