# Personal Clash V0.1 (Android experiment)

Upstream: concord-net/FlClash v0.9.7, commit d488ab617865816df06690b39a98f5a14c9b7f46.
Concord and prism_ui remain the exact upstream submodule revisions. Retain the upstream GPL-3.0 license and dependency notices. This branch is an independently maintained experimental fork, not an official FlClash release.

- Android application ID: com.putao0513.personalclash; CI developer APK suffix: .dev.
- Launcher label and notification channel: Personal Clash. Keep the upstream internal namespace and appName for MethodChannel and subscription User-Agent compatibility.
- Independent Android URL scheme: personalclash; original import URLs still parse in the app. No desktop URL handler changes.
- Update repository is this fork; no official release or production signing is configured.
- HTTP entries display only the existing core-reported process, UID fallback or localized unknown. No domain-based inference; no new decryption hosts or modifications to the VPN, DNS, TLS validation, proxy routing or saved Personal-AdBlock rules.
- Android ARM64 CI runs analyze and three targeted tests, uses the existing packager, checks package ID, ABI and APK signature, and retains a downloadable artifact. It uses disposable runner debug signing. A later build with a different key cannot update an installed developer APK; export settings before replacing it.
- Real-device gate: original and fork install side by side, import the existing profile/override/module, switch the VPN deliberately, confirm requests with a known process and unknown fallback and confirm the app's normal core behavior. HTTPS and capture must be enabled explicitly. Do not bypass certificate pinning or trust errors.
- Next milestone: aggregate actual captured exchanges by process/UID and host; distinguish capture, decryption, rewrites, and visible ad removal. No credential or raw capture logging.

No changes to the upstream repository or Personal-AdBlock repository are intended. No automatic release or signing secrets are used.
