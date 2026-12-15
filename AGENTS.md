# AGENTS.md

ExposeKit is a macOS 13+ menu-bar utility (Swift Package, no Xcode project) that adds window
controls to Mission Control. The checkout directory is `ExposeKit`; the package/product is
`ExposeKit`. `README.md` covers user-facing behavior and limitations; this file is the agent-facing
delta.

## What this project is, and is not

It is a free, MIT-licensed **clean-room reimplementation** of the feature set popularized by the
commercial app Mission Control Plus (Fadel.io; paid, Developer ID signed, notarized, hardened
runtime, `io.fadel.MissionControlPlus`). The behavior was reconstructed from public documentation,
the Accessibility API, and black-box observation of Mission Control; every line in `Sources/` is new
Swift.

It is not a jailbreak, a patch, a crack, a license or trial bypass, or a redistribution of the
original. Do not describe it as one, and do not add anything that would make it one: no dylib
injection, no patching or re-signing of other apps, no circumvention of Mission Control Plus's
Paddle licensing, no copying of its code, strings, or artwork. `work/` exists to answer "what does
the original do?", never "how do we reuse its code?" — the README's clean-room claim depends on that
separation.

## Commands

- `swift test` — unit tests. Only `ExposeKitCore` has tests.
- `swift test --filter ExposeKitCoreTests.GeometryTests` — one suite; append
  `/testQuartzCocoaRoundTrip` for one case. Other suites: `SpatialNavigationTests`,
  `MissionControlDetectorTests`, `WindowDiscoveryTests`, `SettleGateTests`.
- `swift package resolve` — fetch Sparkle 2 (done automatically by `swift build`). Sparkle CLI
  tools (`generate_keys`, `generate_appcast`, `sign_update`) land in
  `.build/artifacts/sparkle/Sparkle/bin/`.
- `make build` — debug `swift build`; `make app` / `./Scripts/build-app.sh` — release
  `build/ExposeKit.app`; `make run` — build and open it.
- `UNIVERSAL=1 ./Scripts/build-app.sh release` — universal build (what CI runs). The script embeds
  `Sparkle.framework` from `.build/artifacts`, adds the `@executable_path/../Frameworks` rpath, and
  ad-hoc signs Sparkle's nested helpers before the app.
- Debug: `EXPOSEKIT_DEBUG=1 build/ExposeKit.app/Contents/MacOS/ExposeKit`, then
  `tail -f ~/Library/Logs/ExposeKit/exposekit-debug.log`.
- Use the `.app` for runtime and permission checks. `swift run` lacks the bundle `Info.plist`,
  `LSUIElement`, and the stable bundle identity macOS uses for TCC grants.
- CI (`.github/workflows/build.yml`, `macos-15`) runs `swift test`, the universal build, and
  `lipo -info`. There is no lint/format/typecheck step.
- Release CI (`.github/workflows/release.yml`) triggers on `v*` tags. It builds the universal app,
  zips it, signs it with the `SPARKLE_ED_KEY` repository secret, generates `appcast.xml`, and
  publishes both assets to the GitHub Release. The tag (minus `v`) must equal
  `CFBundleShortVersionString` and `CFBundleVersion` must be greater than the build in the latest
  published appcast, or the workflow fails.

## Environment

- If `ls`, glob, or `git status` fails with `Operation not permitted`, macOS TCC is blocking this
  Desktop checkout. Direct file reads still work, and
  `git --git-dir=<repo>/.git --work-tree=<repo> ls-files` still enumerates tracked files.

## Layout

- `Sources/ExposeKitCore` — models, Quartz/Cocoa geometry, Mission Control detection, window
  discovery, and AX actions. This is the only target with tests; put logic that needs unit
  coverage here.
- `Sources/ExposeKit` — AppKit/SwiftUI shell: `@main` entry, app delegate, poll monitor, event tap,
  overlays, status bar, onboarding, settings. The test target does not depend on it, so UI behavior
  is verified manually.
- `Resources/Info.plist` — bundle metadata copied by the build script. Version lives here
  (`CFBundleShortVersionString`, `CFBundleVersion`); `AppInfo` reads it. Also holds Sparkle's
  `SUFeedURL` (`releases/latest/download/appcast.xml`) and `SUPublicEDKey`; automatic update checks
  are disabled so updates only happen when the user chooses Check for Updates.
- `Scripts/build-app.sh` — builds, packages, and ad-hoc signs the `.app`, embedding
  `Sparkle.framework` and signing its XPC services, `Updater.app`, and `Autoupdate` inside-out.
  `Scripts/make-icon.py` regenerates the icon (requires Pillow).
- `work/` — local, git-ignored REA (reverse-engineering analysis) evidence: the Mission Control Plus
  report, decompiled C, logs, and `mcp_arm64`. Never commit or ship it, and never copy its code or
  strings into `Sources/`; the README's clean-room claim depends on that separation. Do not execute
  `mcp_arm64`. Any cleanup of the repository's earlier history must remove these paths before
  publication.

## Runtime quirks

- Mission Control is private API. `WindowDiscovery` resolves `_AXUIElementGetWindow` with `dlsym`
  and falls back to PID/title matching; `MissionControlDetector` recognizes macOS 27
  `WindowManager` windows by **owner + layer** (shield 19, Spaces Bar 14, app icons 17) and older
  Dock layer-18/`appicon` windows. Do not make names the primary signal: `kCGWindowName` is hidden
  without Screen Recording, which ExposeKit deliberately does not request. Keep detection in these
  types and test with synthetic `RawWindow`s. The app cannot be sandboxed or shipped on the Mac App
  Store.
- Builds are ad-hoc signed. Rebuilding changes the code identity, so macOS may drop Accessibility
  or Input Monitoring; re-add ExposeKit in System Settings after a rebuild. If the switch looks on
  but `AXIsProcessTrusted()` is still false, the entry is stale: remove/re-add it, or
  `tccutil reset Accessibility io.github.exposekit.ExposeKit`, launch the `.app`, and use its
  “Open Accessibility Settings” prompt to add the current binary. Distribution needs a Developer ID
  and notarization.
- In-app updates use Sparkle (`SPUStandardUpdaterController` in `AppDelegate`, menu item and
  Settings button call `checkForUpdates`). Update archives are authenticated with Sparkle's EdDSA
  signature, so ad-hoc signed builds can update; the `SUPublicEDKey` in `Info.plist` must match the
  private key in the `SPARKLE_ED_KEY` GitHub secret. Never commit the private key. Because each
  ad-hoc build changes code identity, users may still need to re-grant permissions after updating.
  Installs older than the first Sparkle-enabled release cannot update in-app.
- Window-server coordinates are Quartz (top-left origin); AppKit is Cocoa (bottom-left). Use
  `ScreenGeometry` and the main-display height. The 28×28 close button is at
  `(thumbnail.minX - 17, thumbnail.minY - 16)`; tests pin that geometry. Multi-display and
  separate-Spaces setups are not validated.
- Polling is adaptive: ~20 Hz while Mission Control is open, 2 Hz when closed, 0.2 Hz without
  Accessibility. `MissionControlMonitor.generation` invalidates stale `asyncAfter` polls, and the
  overlay stays hidden until `SettleGate` sees stable frames for two polls and 0.15 s. Preserve the
  settle gate so buttons do not flash during the open animation.
- Accessibility calls use a 0.25 s messaging timeout (`WindowDiscovery.axMessagingTimeout`), titles
  are cached per poll window, and event-tap handlers dispatch AX work asynchronously. Keep blocking
  IPC and sleeps out of the C event-tap callback so macOS does not disable the tap.
- Overlay panels: close button at window level 1000, app icons at 998. `isFloatingPanel` resets
  `level`, so set the custom level afterward (see `CloseButtonOverlayController`).
- The event tap is session-level and only swallows events it handles. Keyboard taps may also need
  Input Monitoring; Accessibility alone is not always enough.
- Preferences live in the `io.github.exposekit.preferences` suite, not the bundle domain
  (`defaults read io.github.exposekit.preferences`). Keep preference keys ExposeKit-owned; do not
  reuse preference key names from `work/strings.txt`. The bundle ID
  `io.github.exposekit.ExposeKit` is repeated in `Info.plist`, `AppInfo`, and the `os.Logger`
  subsystems; keep them consistent when renaming.
- App-icon badges are intentionally suppressed when grouping is on or the system already draws
  icons; the toggle may look inert on current macOS. Check `hasSystemAppIcons` /
  `groupingEnabled` before "fixing" it.
- Keep window data local: the README promises no screen recording, no analytics, and no network
  access for window data. Sparkle is the only network client and only contacts GitHub Releases for
  update checks/downloads.

## Manual verification

`swift test` cannot exercise the AppKit shell. To validate overlay or event-tap changes, build the
`.app`, grant Accessibility (and Input Monitoring for keyboard shortcuts), open Mission Control,
hover a thumbnail, and exercise close/minimize/hide/quit/arrows. Do not run it alongside Mission
Control Plus; both draw at the same thumbnail corner.
