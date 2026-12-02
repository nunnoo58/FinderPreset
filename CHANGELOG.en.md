# Changelog

[한국어](CHANGELOG.md) | **English**

The app for each version is available on the [Releases](https://github.com/nunnoo58/FinderPreset/releases) page.

## v1.4.0 (2026-12-02)

- Added "Go to Enclosing Folder" to the right-click menu, which moves the window you are viewing to its parent folder
- Added a progress window when applying to multiple folders. It shows progress and time remaining, and Cancel stops after the current folder
- Changed the confirmation to appear when the estimated time exceeds 1 minute (10 seconds per folder, from 7 folders). It now also appears when applying to several selected folders
- Added an error code and a "Report on GitHub" button for unexpected errors. The button opens a new issue page filled in with the app version, macOS version, and error message

## v1.3.0 (2026-11-23)

- Added "Match Parent Folder" to the right-click menu, which makes the folder's view settings the same as its parent folder's

## v1.2.1 (2026-11-18)

- Changed the error message to explain the reason when no Finder window is open or the frontmost window isn't showing a folder
- Moved the "New Preset from Current Finder Window" button in the sidebar to the right of the Delete (−) button

## v1.2.0 (2026-11-18)

- Icon size is now chosen from 16, 32, 64, 128, 256, and 512 (the slider shows 6 tick marks)
- Icon sizes imported from the current view and in existing presets are rounded to the nearest step

## v1.1.1 (2026-11-17)

- Fixed the app window briefly appearing or staying open when applying or saving from the right-click menu while the app is closed
- Fixed "Edit Presets…" in the right-click menu not opening the app window
- Reopening the app from the Dock or "Edit Presets…" while it is handling a request now shows the window, and the app no longer quits when done
- Removed the icon in front of "View Presets" in the right-click menu

## v1.1 (2026-11-16)

- Added support for English macOS
- Added an app language setting (Settings → Language: System Default, 한국어, English)
- Finder is now controlled by the app itself. Only the app needs permissions; the Finder extension needs none
- When saving the current view from the right-click menu, the name prompt comes to the front so you can type right away, and the saved preset appears in the app's list immediately
- When a permission is missing, the app tells you which setting to turn on (including "Device Control and Data Access" on macOS 27)

## v1.0.1 (2026-11-12)

- Changed the app's notices, dialogs, and error messages to polite Korean

## v1.0 (2026-11-12)

- First public release
- Apply a preset to a folder from right-click → View Presets
- Apply to subfolders (applied once to the subfolders that exist at that moment)
- Save the current view as a preset
- Add, edit, delete, and reorder presets in the app window
