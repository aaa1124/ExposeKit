# ExposeKit

**Window controls for macOS Mission Control.** Hover a window in Mission Control and close it,
minimize it, hide its app, quit it, or drive the whole grid from the keyboard — without leaving
the overview.

ExposeKit is a free, open-source, clean-room implementation of the idea popularized by
[Mission Control Plus](https://fadel.io). It is not affiliated with Fadel.io and contains no code
or artwork from the original app.

![ExposeKit icon](Resources/AppIcon-1024.png)

## Features

- **Close button** on the Mission Control window under the pointer. Click it, or middle-click the
  thumbnail, to close the window without leaving Mission Control.
- **Keyboard actions** while Mission Control is open (letters follow the active keyboard layout):
  - `⌘W` close the window under the pointer
  - `⌥⌘W` close all windows of that app
  - `⌘H` hide the app
  - `⌥⌘H` hide every other app
  - `⌘M` minimize the window
  - `⌘Q` quit the app (Finder is protected)
  - `← ↑ → ↓` move the pointer to the nearest window in that direction
  - `Return` or keypad `Enter` activate the window under the pointer
  - `Escape` remove ExposeKit's overlay and let Mission Control close
- **Optional app-icon badges** under thumbnails when Mission Control does not group windows by app
  and the system is not already drawing them.
- **Menu-bar only** (`LSUIElement`): no Dock icon, no background window when Mission Control is closed.
- **Adaptive polling**: ~20 Hz while Mission Control is open, 2 Hz when it is closed, 0.2 Hz when
  Accessibility permission is missing.
- **Onboarding** for Accessibility and Input Monitoring, with a direct link to the right System
  Settings pane.
- **Start at login** through `SMAppService` (macOS 13+), with the UI reporting registration errors.
- **In-app updates** through [Sparkle](https://sparkle-project.org/): **Check for Updates…**
  downloads, verifies, installs, and relaunches automatically. Updates are hosted on this
  repository's GitHub Releases.
- **Diagnostics** from the menu: copies the current Mission Control window/thumbnail state to the
  clipboard for bug reports (window titles are omitted).
- No analytics, no screen recording, no network access for window data. Update checks only request
  the appcast and update archive from GitHub Releases.

## Requirements

- macOS 13 Ventura or later. Developed and tested on macOS 27.2 (Apple silicon).
- **Accessibility API access** — required to read window positions/titles and press the real
  window buttons. The System Settings pane and grant flow depend on macOS version:
  - macOS 13–26: **Privacy & Security → Accessibility**.
  - macOS 27.0–27.2: **Privacy & Security → Device Control and Data Access**.
  - macOS 27.3+: **Privacy & Security → System & App Protection Override**. Apple split the old
    pane into that and an **Accessibility** pane that only holds assistive apps. macOS no longer
    prompts: click **+**, choose `ExposeKit.app`, click **Override System Protections**, click
    **OK** on each capability, then **Allow System & App Protection Override** and authenticate.
    The onboarding and Settings windows show these steps automatically for the running macOS
    version (`PermissionGuidance`).
- **Input Monitoring** permission is recommended for keyboard shortcuts. On some macOS versions
  an Accessibility grant is enough for mouse event taps, but keyboard taps need Input Monitoring.
- Xcode 16 or later to build. The project is a Swift Package, not an Xcode project.

## Build and run

```bash
swift test                 # unit tests (geometry, spatial navigation, detector)
./Scripts/build-app.sh     # native build -> build/ExposeKit.app
open build/ExposeKit.app
```

Universal build (Apple silicon + Intel):

```bash
UNIVERSAL=1 ./Scripts/build-app.sh
```

The build script embeds Sparkle and ad-hoc signs the app and Sparkle's nested helpers. That is
enough for local use, but macOS ties Accessibility permission to the app's code identity: if you
rebuild or update the binary, you may need to remove and re-add ExposeKit in the permissions pane
for your macOS version (Accessibility on macOS 13–26, Device Control and Data Access on macOS
27.0–27.2, System & App Protection Override on macOS 27.3+). For distribution, sign with a
Developer ID and notarize.

### First launch

1. Open ExposeKit. The onboarding window shows the pane and steps for your macOS version.
   - macOS 13–26: open **System Settings → Privacy & Security → Accessibility**, turn on
     ExposeKit, then **Check Again**.
   - macOS 27.0–27.2: open **System Settings → Privacy & Security → Device Control and Data
     Access**, turn on ExposeKit and allow it to control your Mac, then **Check Again**.
   - macOS 27.3+: open **System Settings → Privacy & Security → System & App Protection
     Override**, click **+**, choose `ExposeKit.app`, click **Override System Protections**,
     click **OK** on each capability, click **Allow System & App Protection Override** and
     authenticate, then **Check Again**. macOS 27.3 no longer prompts for this permission.
2. Grant **Input Monitoring** if you want the keyboard shortcuts.
3. Open Mission Control (swipe up, `⌃↑`, or F3). Hover a window; a white close button appears on its
   top-left corner.
4. The menu-bar icon opens Settings, Refresh, Diagnostics, Check for Updates, About, and Quit.

## How it works

The implementation is deliberately small and split into a testable core and the AppKit shell.

```
Sources/
  ExposeKitCore/
    Models.swift                 RawWindow / WindowSnapshot / ArrowDirection
    Geometry.swift               Quartz <-> Cocoa conversions, close-button rect, spatial navigation
    SettleGate.swift             Testable layout settle/dismiss state machine
    MissionControlDetector.swift WindowManager/Dock detection, expose-group-apps preference
    WindowDiscovery.swift        CGWindowList + AX window matching, private window-ID bridge
    WindowActions.swift          AX close/minimize/hide/quit, synthetic click and pointer movement
    Permissions.swift            Accessibility + Input Monitoring helpers
    PermissionGuidance.swift     Version-aware permission pane name and steps (macOS 27.3 split)
  ExposeKit/
    ExposeKitMain.swift          NSApplication entry point
    AppDelegate.swift            Wiring, launch, onboarding, termination
    AppActivation.swift          macOS 13/14-compatible app activation helper
    MissionControlMonitor.swift  Adaptive poll loop, settle detection, hover state, event-tap delegate
    CloseButtonOverlayController.swift  Layer-1000 non-activating panel + custom closebox drawing
    EventTapController.swift     Session CGEventTap (mouse down/up, key down, mouse moved)
    StatusBarController.swift    Menu bar item, Settings window, diagnostics
    SettingsStore.swift          UserDefaults-backed toggles
    SettingsView.swift           SwiftUI settings form
    OnboardingWindowController.swift  First-run permission UI
    LoginItemController.swift    SMAppService wrapper
    AppIconOverlayController.swift    Optional app-icon badges
    SingleInstance.swift         Prevent two copies running
    DebugLog.swift               Opt-in development log (EXPOSEKIT_DEBUG=1)
```

### Mission Control detection

On macOS 27, Mission Control is drawn by `WindowManager.app`, which publishes a full-screen shield
at window layer 19, the Spaces Bar at layer 14, and the app-icon layer at layer 17. ExposeKit
detects these by **owner and layer**, not by `kCGWindowName`: macOS hides window names from apps
without Screen Recording permission, and ExposeKit does not request it. Older releases fall back to
a Dock-owned layer-18 window (or a window named `appicon` where names are available). The Dock's
localized name is resolved at runtime, so detection works with a localized Dock.

The real app windows are **repositioned to their thumbnail frames** while Mission Control is open.
`CGWindowListCopyWindowInfo(.optionOnScreenOnly)` therefore gives the correct thumbnail rectangle,
while the AX window keeps the original frame. The app matches the two by window ID using the
long-standing private symbol `_AXUIElementGetWindow` (via `dlsym`), and falls back to a
PID + title match if that symbol is unavailable. This is the same technique used by most
window-management utilities, and it is why the app cannot be sandboxed or shipped on the Mac App
Store.

### Overlay

The close button is a 28×28 borderless `NSPanel` at window level 1000 with
`canJoinAllSpaces | stationary | ignoresCycle | fullScreenAuxiliary`, `ignoresMouseEvents = true`,
and a custom-drawn white circle with a grey ×. It is positioned so its center sits on the
thumbnail's top-left corner:

```
quartzRect = (thumbnail.minX - 17, thumbnail.minY - 16, 28, 28)
```

The panel is created once and reused. Overlay updates are suppressed until the captured thumbnail
frames have been stable for two polls, which prevents a close button from flashing at the wrong
corner during Mission Control's opening animation. The same gate is re-armed whenever a settled
layout moves or Mission Control is dismissed, so the button is ordered out on the first frame of the
closing animation instead of following the thumbnails back to their windows.

### Event tap and actions

While Mission Control is open, a session-level `CGEventTap` listens for left-mouse-up,
other-mouse-up, key-down, and mouse-moved events. A click inside the close-button rect (or a
middle-click inside the thumbnail) is swallowed and closes the window through
`AXUIElementPerformAction(AXCloseButton, AXPress)`. A missing close button falls back to the AX
cancel button. Hotkeys are swallowed only when handled; everything else passes through to Mission
Control. Clicking a thumbnail with Return is done by posting a real click at its center, so Mission
Control performs its normal activation/dismissal animation.

## Limitations and compatibility

- Mission Control and its Accessibility tree are **not public APIs**. Apple can change window names,
  layers, or the thumbnail layout in any macOS release. The detector is written to degrade to a
  no-op rather than misbehave, but a future release may need a matching update.
- `_AXUIElementGetWindow` is private. The title/PID fallback is less precise when two windows of the
  same app share a title.
- Tested with one display on macOS 27.2. Multi-display, “Displays have separate Spaces”, Stage
  Manager, and full-screen Space behavior should be validated on your setup; the app uses global
  Quartz coordinates and the main-display height for the flip.
- App-icon badges are intentionally shown only when the system is not already drawing its own app
  icons. On current macOS the system usually wins, so the toggle may appear to do nothing.
- The overlay does not clamp itself to the screen edge. A thumbnail whose top-left corner is
  within 17 pt of the left edge gets a partially off-screen button, matching the original's
  geometry.
- Login item registration requires the app to live in a stable location (ideally `/Applications`).
  Ad-hoc signed builds may be rejected by `SMAppService`; the Settings UI reports the error.
- In-app updates are authenticated with Sparkle's EdDSA signature, so they work even for ad-hoc
  signed builds. However, because each build has a different ad-hoc code identity, macOS may drop
  Accessibility and Input Monitoring after an update; re-add ExposeKit in System Settings if needed.
- Builds from before Sparkle was integrated (v0.1.0) cannot update themselves in-app; install the
  first Sparkle-enabled release manually once.
- Do not run ExposeKit alongside the closed-source Mission Control Plus. Both draw a close button at
  the same top-left corner of each thumbnail, so the overlays will sit on top of each other.

## Development

The Source link uses the repository URL in `Sources/ExposeKit/AppInfo.swift`. “Check for Updates…”
is handled by Sparkle using `SUFeedURL` and `SUPublicEDKey` in `Resources/Info.plist`.

```bash
swift test
EXPOSEKIT_DEBUG=1 build/ExposeKit.app/Contents/MacOS/ExposeKit
tail -f ~/Library/Logs/ExposeKit/exposekit-debug.log
```

### Releasing an update

Releases are built and published by `.github/workflows/release.yml` when a `v*` tag is pushed. The
workflow builds a universal app, zips it with `ditto`, signs the archive with Sparkle's EdDSA key,
generates `appcast.xml`, and attaches both files to the GitHub Release. The app's
`SUFeedURL` points at `releases/latest/download/appcast.xml`, so no separate feed hosting is needed.

1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` and commit.
2. Tag the commit with the matching version, e.g. `git tag v0.2.0`.
3. Push the commit and tag.

The workflow requires the repository secret `SPARKLE_ED_KEY`, containing the private EdDSA key used
by `generate_appcast`. Its public counterpart is the `SUPublicEDKey` value in
`Resources/Info.plist`. Generate a keypair once with Sparkle's `generate_keys` tool, add the public
key to `Info.plist`, and store the private key only in GitHub Actions secrets (never commit it).
The release workflow fails if the tag does not match `CFBundleShortVersionString`, or if
`CFBundleVersion` is not greater than the build in the latest published appcast.

The debug log is off unless `EXPOSEKIT_DEBUG=1` (or the `debugLogging` preference is true), and
records event-tap installation, Mission Control open/close, captured thumbnail counts, overlay
moves, click targets, and close results. It is written with owner-only permissions, never follows
symlinks, and rotates to `exposekit-debug.log.1` at 2 MB.

`Scripts/make-icon.py` regenerates the original app icon with Pillow; no third-party icon assets
are used.

## Credits and license

ExposeKit is an independent clean-room project. The behavior was reconstructed from public
documentation, the Accessibility API, and black-box observation of Mission Control. It does not
include code, strings, or image assets from Mission Control Plus.

MIT License. See [LICENSE](LICENSE).
