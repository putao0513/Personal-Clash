# Personal Clash V0.2 (Android experiment)

Upstream: concord-net/FlClash v0.9.7, commit d488ab617865816df06690b39a98f5a14c9b7f46.
Concord and prism_ui remain the exact upstream submodule revisions. Retain the upstream GPL-3.0 license and dependency notices. This branch (`personal/v0.2`) is an independently maintained experimental fork, not an official FlClash release.

- Android application ID: `com.putao0513.personalclash` (with fixed self-managed release signing configured via GitHub Secrets); `.dev` suffix is only used when no signing keystore is present.
- Migrating from V0.1 `.dev`: install V0.2 (`com.putao0513.personalclash`) side by side, export/import your profile and settings, verify VPN/MITM behavior, and then uninstall V0.1 `.dev`. All future V0.2+ releases share the same signing key and support direct in-place upgrades and in-app update checks.
- Independent Android URL scheme: `personalclash`; original import URLs (`clash://`, `clashmeta://`, `flclash://`) still parse in the app.
- HTTP request list resolves installed Android app labels and icons, supports searching by Chinese/localized app label and UID, and provides long-press filtering (`Only this app` / `Only this domain`).
- Requests page adds an `App` (`RequestsSegment.apps`) aggregation view combining `ConnectionLog` and `MitmExchangeSummary` per app and domain, distinguishing rule blocks (`REJECT` / `REJECT-DROP`), MITM decryption, HTTP rewrites, and traffic, with one-tap drill-down into Connections or HTTP.
- Android ARM64 CI caches Flutter, Go, Rust, and Gradle artifacts, runs `dart format`, `flutter analyze`, `test/lint`, targeted unit/widget tests, builds signed `arm64-v8a` APK, and publishes a GitHub Pre-release.
