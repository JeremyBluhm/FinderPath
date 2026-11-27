A free, native address bar for the original macOS Finder: press ⌘L, paste a path, hit Return.

**Assets**

- `FinderPath-macOS-arm64.zip`: the app for Apple silicon, built by GitHub Actions from this tag (see the workflow run for the full log).
- `FinderPath-source.tar.gz`: the source archive packaged in the same run.
- `SHA256SUMS`: check with `shasum -a 256 -c SHA256SUMS --ignore-missing`.

**Before you open it**

The app is ad-hoc signed and **not notarized**. macOS blocks the first launch; allow it under System Settings → Privacy & Security → Open Anyway. FinderPath then asks for Accessibility and Automation → Finder. If you prefer not to bypass Gatekeeper, build from source with `./scripts/build.sh` and `./scripts/install.sh`.

Tested on macOS 26.6.2 (Apple silicon). Known limitations are listed in the README.
