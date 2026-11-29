<p align="center">
  <img src="docs/media/hero.svg" width="100%" alt="FinderPath: an editable address bar for the original macOS Finder. Animated illustration in which breadcrumbs turn into an editable path after Command-L, a path is typed and Return shows the new location.">
</p>

<p align="center">
  <a href="https://github.com/JeremyBluhm/FinderPath/releases/latest/download/FinderPath.dmg"><b>Download DMG</b></a> &nbsp;·&nbsp;
  <a href="https://jeremybluhm.github.io/FinderPath/">Website & interactive demo</a> &nbsp;·&nbsp;
  <a href="#install">Install</a> &nbsp;·&nbsp;
  <a href="#use-it">Use it</a> &nbsp;·&nbsp;
  <a href="#permissions">Permissions</a> &nbsp;·&nbsp;
  <a href="#known-limitations">Limitations</a> &nbsp;·&nbsp;
  <a href="docs/README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://github.com/JeremyBluhm/FinderPath/actions/workflows/ci.yml"><img src="https://github.com/JeremyBluhm/FinderPath/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
</p>

**Press ⌘L in Finder, paste a path, hit Return.** FinderPath gives the Finder you already use a keyboard-first address bar. It shows clickable breadcrumbs, turns into a text field when you need one, completes local folder names and, when you paste a file path, opens the folder with that file selected. No replacement file manager, no extra windows.

<p align="center">
  <img src="docs/media/demo.gif" width="100%" alt="Screen recording of a Finder window with FinderPath. Command-L selects the current path, a pasted file path opens the folder Invoices 2026 with invoice-0142.pdf selected, typing with Tab completion opens Projects/Website Redesign, and a click on the FinderPath Demo breadcrumb goes back up.">
</p>
<p align="center"><sub>Real screen recording on macOS 26.6.2, demo folders only: ⌘L → paste → Return → file selected · Tab completion · breadcrumb click.</sub></p>

## Why

Finder can show a path bar and has *Go to Folder* (⇧⌘G), but there is no address field you can simply click, paste into and edit. FinderPath fills that gap. It runs as a small native menu bar app and places the bar on the area of Finder's own bottom path bar. If that bar is hidden, it uses a free outer edge of the window.

- **Paste and go.** ⌘L selects the whole current path. Paste, press Return, and the *same* Finder window or tab navigates there.
- **Files, too.** A path to a file opens its parent folder and selects the file.
- **Breadcrumbs.** Click any segment to jump up. Right-click to copy a path, open a subfolder or open Terminal there.
- **Local completion.** Tab completes, ↑/↓ and Return pick a suggestion. Folders come first; hidden entries appear when you type a leading dot.
- **File choosers.** Native Open dialogs also get a path field, including browser upload choosers. It uses the free area beside Cancel and Open; the existing controls stay accessible. Paste a full folder or file path, `~/…` or a local `file://` URL. The final Open/Upload confirmation remains yours.
- **Recent folders.** The clock button copies the current address or reopens recent locations. History stays in local preferences and can be turned off or cleared.
- **Native and quiet.** Swift and AppKit, no third-party dependencies, no Electron, no WebViews, no telemetry, no update service. Works completely offline.

<table>
  <tr>
    <td width="50%"><img src="docs/media/screenshot-file-selected.png" alt="Finder window showing the folder Invoices 2026 with invoice-0142.pdf selected; the FinderPath bar at the bottom shows the breadcrumbs Macintosh HD, Users, Shared, FinderPath Demo, Clients, Acme Studio, Invoices 2026."></td>
    <td width="50%"><img src="docs/media/screenshot-autocomplete.png" alt="FinderPath in edit mode with the path /Users/Shared/FinderPath Demo/Projects/ and a suggestion list showing the folders Brand Guidelines, Mobile App and Website Redesign."></td>
  </tr>
  <tr>
    <td align="center"><sub>Paste a file path: the folder opens with the file selected.</sub></td>
    <td align="center"><sub>Suggestions from the local file system while you type.</sub></td>
  </tr>
</table>

## Install

Requirements: macOS 13 or later. Built and tested on **macOS 26.6.2 (25G83), Apple silicon, Swift 6.3.1**. Earlier macOS versions are not tested in practice.

### Option A: build from source (recommended)

You need Xcode or the Apple Command Line Tools. There are no downloaded binary dependencies.

```sh
git clone https://github.com/JeremyBluhm/FinderPath.git
cd FinderPath
./scripts/build.sh      # → build/FinderPath.app
./scripts/install.sh    # → /Applications/FinderPath.app (no sudo)
```

`install.sh` accepts another target folder, e.g. `./scripts/install.sh "$HOME/Applications"`. It only replaces an app with the bundle ID `de.local.FinderPath`, quits the running copy and keeps the previous version in `build/previous-installation/`.

Signing uses a local Apple Development or Developer ID identity if one exists, otherwise free ad-hoc signing. Pick one with `FINDERPATH_SIGN_IDENTITY`, or force ad-hoc with `FINDERPATH_SIGN_IDENTITY=-`. Keep the same identity and install location so macOS keeps your privacy permissions; ad-hoc rebuilds may ask again. No paid developer account is needed.

### Option B: prebuilt app

**[Download FinderPath.dmg](https://github.com/JeremyBluhm/FinderPath/releases/latest/download/FinderPath.dmg)**, open it, and drag FinderPath into Applications. The [release](https://github.com/JeremyBluhm/FinderPath/releases/latest) also contains a ZIP, source archive and `SHA256SUMS`. Version 1.0.1 was built and verified locally from the tagged source; the [release workflow](.github/workflows/release.yml) packages the same assets for future tags. This is an Apple silicon build.

```sh
shasum -a 256 -c SHA256SUMS --ignore-missing
```

> [!IMPORTANT]
> The prebuilt app is **ad-hoc signed and not notarized** (there is no Apple Developer ID behind it). macOS blocks the first launch. To allow it, open **System Settings → Privacy & Security** and choose **Open Anyway** for FinderPath. Apple silicon only. If you would rather not do that, use Option A.

## Use it

| Action | How |
|---|---|
| Edit the path | Click the free area of the bar or press **⌘L** (or **⌘⇧L**, selectable in settings). The whole path is selected. |
| Go | **Return** navigates the current Finder window or tab. |
| Cancel | **Escape** |
| Complete | **Tab**, or **↑/↓** and **Return** in the suggestion list |
| Copy, paste, select all | **⌘C**, **⌘V**, **⌘A** (native text field) |
| Jump up | Click a breadcrumb. Right-click for *Copy path*, subfolders and *Open in Terminal*. |
| Recent places | Clock button: copy the current address or open a recently visited folder |

**Accepted input:** absolute and relative Unix paths, `~`, `..`, spaces, Unicode, single or double quotes around a path, local `file://` URLs, `/Volumes`, iCloud Drive and mounted network paths. Relative paths are resolved against the current folder. Shell backslash escapes are left as typed. `smb://server/share` is handed to macOS, which may show its own connect dialog; URLs with an embedded user name or password are rejected.

## Permissions

FinderPath asks for exactly two permissions and explains both in its settings window:

- **Accessibility**: to follow position, size, focus, tab and window changes of Finder windows and recognize native Open dialogs in the active application. Chooser navigation uses the same permission to enter the requested path in the system dialog.
- **Automation → Finder**: to read the current folder of a specific Finder window and to set its target. On the tested macOS 26.6.2, Finder does not expose `AXDocument`, so FinderPath does not guess paths from window titles.

It does **not** request Screen Recording, Full Disk Access, Input Monitoring or administrator rights. Protected folders keep their normal macOS access rules. If you declined Automation, use *Allow Finder access…* in the settings or fix it under System Settings → Privacy & Security → Automation.

## How it works

Public Apple APIs do not allow adding a real text field to Finder's toolbar or attaching a true child window to another app's window. FinderPath therefore uses a carefully tracked, non-activating AppKit panel:

- **FinderMonitor**: `AXObserver` and `NSWorkspace` events for window, focus, app, display and Space changes.
- **FinderBridge**: typed Apple Events based on Finder's scripting dictionary, on a serial queue with a timeout, addressed to a concrete Finder window. No AppleScript string building, no shell navigation.
- **AddressBar**: a non-activating `NSPanel` with native text input, breadcrumb buttons, a suggestion table, SF Symbols and system colors. Finder stays the active app.
- **Movement**: while a window moves, only cached geometry and WindowServer positions are used. A window-bound display link requests the connected displays' maximum refresh rate and follows display changes; it stops afterwards. There is no polling timer in normal idle. Finder and the panel are separate processes, so a small tracking delay can remain; public APIs do not offer an atomic cross-process window attachment.

If FinderPath cannot find a safe spot, for example for minimized windows, virtual locations without a file URL or unclear window matches, it hides the bar instead of guessing. Design notes with Apple sources and a review of comparable open-source projects are in [docs/RESEARCH.md](docs/RESEARCH.md) (German).

## Known limitations

> [!NOTE]
> FinderPath is an external panel that follows Finder windows. It is not a true Finder subview, and perfect frame-by-frame alignment cannot be guaranteed with this architecture.

- Only the **focused** Finder window gets the interactive Finder bar; other windows keep Finder's own path bar. That bar hides when another app becomes active; recognized native Open dialogs use their own path field.
- Native Open dialogs are detected separately in the active application. They do not publish a reliable full current-folder URL, so their field starts empty and accepts full paths, `~/…` and local `file://` URLs rather than guessing a relative base. Custom file pickers and Save dialogs are not supported. If the chooser has no safe free area, the bar stays hidden.
- **Not fully verified:** Stage Manager (it was switched off during testing), Quick Look in every state, arbitrary multi-Space setups, every Finder special view, concrete SMB servers, external volumes, iCloud download states and future macOS updates.
- Launch at login and all Terminal and context menu variants are implemented, but they have not been checked across a full system matrix. A multi-day endurance run is still pending.
- A hanging network file system cannot be hard-cancelled through Foundation. The UI stays usable, but follow-up lookups may wait until the volume responds.
- No comparison against other tools such as FinderCue has been measured, so none is claimed.

Everything that was actually tested, including failed runs and fixed bugs, is listed in [docs/TESTING.md](docs/TESTING.md) (German).

## Resource usage

Measured on the test machine. These are measurements, not guarantees:

| Metric | Result |
|---|---|
| Physical memory footprint | about 22–25 MB in the measured runs (final release sample: 23.6 MB, peak 24.6 MB) |
| Resident set size (RSS) | higher, roughly 57–100 MB depending on warmed-up AppKit and system pages |
| CPU in the background | 0.00 s extra CPU time over a warmed-up 30-second background interval, at 0.01 s resolution. Right after launch or while working in Finder, 20-second samples showed about 0.5–0.7 % of one core. |
| Leaks | One run of Apple's `leaks` on a debug build after a full input and navigation sequence reported 0 leaks. That is a single check, not proof for every long-running session. |

## Settings and uninstall

The menu bar icon opens settings, pause, history clearing and uninstall. You can hide the icon; opening FinderPath again shows the settings. Launch at login uses `SMAppService.mainApp` and is off by default.

```sh
./scripts/uninstall.sh                    # quit, unregister login item, move app to Trash
./scripts/uninstall.sh --purge-settings   # also remove local settings and history
```

Finder settings and your files are never changed. macOS manages the privacy permissions you granted earlier.

## Development

```sh
swift test                                   # unit tests for path parsing, breadcrumbs and completion
./scripts/build.sh && ./scripts/package.sh   # DMG, app ZIP, source archive and SHA256SUMS in build/
```

The UI checks in `scripts/` (`ui-test.swift`, `window-test.swift`, `mouse-test.swift`, …) open and drive **their own Finder test window** with real keyboard and mouse events. Run them only when you are not using the Mac at the same time, and always pass a new, not yet existing fixture path such as `/private/tmp/FinderPath-Test-unique`. `swift scripts/dialog-test.swift` creates its own native file chooser and temporary fixture; its controller runs off the main thread so the chooser can process input. `restart-test.swift` restarts Finder on purpose. `python3 scripts/measure.py --seconds 30` samples CPU and memory. The app icon is generated with `swift scripts/icon.swift` and `iconutil`.

## Privacy

FinderPath contains no HTTP client, analytics or update check. Recent folders are stored only in local user defaults and can be disabled or cleared. Network access can only happen when you explicitly enter an `smb://` address or a path on an already mounted network volume.

## License

[MIT](LICENSE). FinderPath is an independent project and is not affiliated with Apple. Finder and macOS are trademarks of Apple Inc.
