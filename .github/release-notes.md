A free, native address bar for the original macOS Finder: press ⌘L, paste a path, hit Return.

**Assets**

- `FinderPath.dmg`: open and drag FinderPath to Applications.
- `FinderPath-macOS-arm64.zip`: the app for Apple silicon. Version 1.0.1 was built and verified locally from the tagged source with the repository's build and packaging scripts.
- `FinderPath-source.tar.gz`: the source archive packaged in the same run.
- `SHA256SUMS`: check with `shasum -a 256 -c SHA256SUMS --ignore-missing`.

**Before you open it**

The app is ad-hoc signed and **not notarized**. macOS blocks the first launch; allow it under System Settings → Privacy & Security → Open Anyway. FinderPath then asks for Accessibility and Automation → Finder. If you prefer not to bypass Gatekeeper, build from source with `./scripts/build.sh` and `./scripts/install.sh`.

Tested on macOS 26.6.2 (Apple silicon). Known limitations are listed in the README.

**1.0.1 improvements**

- Centered, intrinsic-height native path input and completion labels; explicit table row sizing prevents clipping on macOS 26.
- Window-bound display link follows display changes and requests the display's maximum refresh rate during movement, instead of a fixed 60 Hz limit. A small cross-process tracking delay can remain.
- Correct inline caret in the README animation, direct DMG download and a GitHub Pages website.
- Keep navigation bound to the stable front Finder window ID; release input focus without raising a stale Accessibility window object.
