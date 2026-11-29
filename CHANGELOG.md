# Changelog

## Unreleased

- Keep the path field visible in Open panels with an Options button by selecting the largest free interval on the action row instead of discarding all space after the first control.

- Add a path field to native Open panels, including browser upload choosers. Place it in verified free space beside the confirmation controls and keep the final file selection manual.
- Detect chooser windows separately from Finder and validate their stable window identity during navigation. Accept full paths, tilde paths and local file URLs without inventing a current-directory URL.
- Add a native chooser regression harness for folder navigation, file selection, errors and dismissal.

## 1.0.1 — 2026-11-27

- Center the native path field using its intrinsic height. Center completion icons and labels with Auto Layout and explicit row sizing, preventing clipped text on macOS 26.
- Use a window-bound display link during movement and request the connected displays' maximum refresh rate. A small cross-process position delay can remain.
- Validate the stable front Finder window ID immediately before navigation, including for folder paths. Do not reject a valid target merely because Finder replaced its Accessibility window object.
- Return input focus through AppKit without raising a saved Finder AX window, preventing a stale window object from switching the selected Finder window or tab during submission.
- Keep the README animation's caret in the same text run as the typed prefix.
- Add a verified DMG with an Applications shortcut, release download links, checksums, and a responsive GitHub Pages site with an interactive, clearly labeled illustration.
- Add real layout and overlapping-window regressions. Make file-selection verification independent of Finder view and hidden extensions.

## 1.0.0 — 2026-11-27

Initial native Finder address bar: editable paths, clickable breadcrumbs, local completion, file selection, history, settings, permissions onboarding, optional launch at login, build/install/uninstall scripts and MIT license.
