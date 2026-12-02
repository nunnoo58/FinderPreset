# FinderPreset

[한국어](README.md) | **English**

> This app was built with Claude, an AI assistant by Anthropic. Coding, building, and documentation were done together with Claude.

A macOS app that saves Finder folder view settings as presets and applies them straight from Finder's right-click menu. Settings are stored per folder, so applying a preset to one folder does not affect others.

- Requires macOS 15 or later, with the macOS language set to Korean or English.
- The app is available in Korean and English. Choose the language in the app menu → Settings (⌘,). By default it follows the macOS language.
- Tested on: MacBook Pro 14 (M5, macOS 27.2)
- The app is not notarized by Apple, so a warning appears on first launch. See [First launch](#2-first-launch).

## Latest version: v1.4.0

- Added "Go to Enclosing Folder" to the right-click menu, which moves the window you are viewing to its parent folder
- Added a progress window when applying to multiple folders. It shows progress and time remaining, and Cancel stops after the current folder
- Changed the confirmation to appear when the estimated time exceeds 1 minute (10 seconds per folder, from 7 folders). It now also appears when applying to several selected folders
- Added an error code and a "Report on GitHub" button for unexpected errors. The button opens a new issue page filled in with the app version, macOS version, and error message

See [CHANGELOG.en.md](CHANGELOG.en.md) for earlier versions, and get the app from the [latest release](https://github.com/nunnoo58/FinderPreset/releases/latest).

## Why I made this

(To be written)

## Who it's for

(To be written)

## What a preset contains

| Group | Settings |
| --- | --- |
| General | View style (icon, list, column, gallery), sort by |
| Icon view | Icon size, text size, label position, item info, icon preview |
| List view | Icon size, text size, relative dates, calculate all sizes, icon preview |
| Column view | Text size, icons, icon preview, preview column |

Sort by can be None, Snap to Grid, Name, Kind, Date Last Opened, Date Added, Date Modified, Date Created, Size, or Tags. None and Snap to Grid apply only in icon view.

## Installation

### 1. Download the app

1. Download `FinderPresets-v<version>.zip` from [Releases](../../releases) and unzip it.
2. Move `FinderPresets.app` to the Applications folder.

### 2. First launch

This app is not signed with a paid Apple Developer certificate or notarized by Apple; it is signed with a certificate the author created. When you first open it after downloading, macOS blocks it and shows a warning similar to this:
~~Looking for someone to donate $100~~
```
"FinderPresets" Not Opened
Apple could not verify "FinderPresets" is free of malware that may harm your Mac or compromise your privacy.
```

Since macOS 15, right-click → Open no longer bypasses this warning. Allow it once as follows, and it will open without a warning afterward.

1. Double-click the app and click **Done** in the warning. Do not click **Move to Trash**.
2. Open System Settings → Privacy & Security and scroll down to the Security section.
3. Next to the message that "FinderPresets" was blocked, click **Open Anyway** and confirm with your password or Touch ID.
4. Click **Open** in the dialog that appears.

If **Open Anyway** is not shown, try launching the app again and check once more. The button appears only for about an hour after a launch attempt.

If you are comfortable with Terminal, you can instead remove the download flag (quarantine attribute):

```
xattr -dr com.apple.quarantine /Applications/FinderPresets.app
```

Download the app only from this repository's [Releases](../../releases). Files from elsewhere may have been tampered with, even if they have the same name.

### 3. Turn on the Finder extension

If the top of the app window says "The Finder extension is off, so it doesn't appear in the right-click menu.", click **Turn On Extension** and turn on "Finder Presets". Once the notice disappears, **View Presets** appears in Finder's right-click menu.

### 4. Allow permissions

Only the app (FinderPresets) needs permissions.

- **Automation**: The first time you apply a preset, a prompt says "FinderPresets" wants to control Finder and System Events → Allow
- **Device Control and Data Access**: A prompt may not appear, so turn on "FinderPresets" yourself in System Settings → Privacy & Security → Device Control and Data Access. On macOS 26 and earlier this is called **Accessibility**. If it is off, the app tells you where to turn it on when you apply a preset.

### Notes

- **Updating**: Replace `FinderPresets.app` in the Applications folder with the new version. Your presets are kept.
- **If no prompt appears or you denied it by mistake**: Reset the permissions in Terminal with the commands below, then apply again.
  ```
  tccutil reset AppleEvents com.nunnoo.FinderPresets
  tccutil reset Accessibility com.nunnoo.FinderPresets
  ```
- **Uninstalling**: Move the app to the Trash and delete the preset folder `~/Library/Application Support/FinderPresets/`. View settings already applied to folders stay as they are.

## Usage

| Action | How |
| --- | --- |
| Apply to the folder you are viewing | Right-click empty space in the window → View Presets → choose a preset |
| Apply to a specific folder | Right-click the folder → View Presets → choose a preset |
| Apply to subfolders too | Right-click → View Presets → Apply to Subfolders → choose a preset |
| Match the parent folder | Right-click → View Presets → Match Parent Folder |
| Go to the enclosing folder | Right-click → Go to Enclosing Folder |
| Save the current view | Right-click → View Presets → Save Current View as Preset… |
| Edit presets | Right-click → View Presets → Edit Presets…, or open the app |

- Right-clicking a file applies the preset to the folder that contains it.
- When you choose an item from the right-click menu, the app launches without a window, applies the preset, and quits when done.
- Applying to subfolders copies the settings once to the subfolders that exist at that moment. Folders created later and later changes to the parent are not followed.
- If there are 7 or more folders to apply to, a confirmation showing the estimated time (10 seconds per folder) appears first. While applying to multiple folders, a progress window shows the time remaining, and Cancel stops after the current folder.
- Match Parent Folder reads the parent folder's view settings and applies them to the folder as they are. Nothing is saved to the preset list.
- Go to Enclosing Folder moves the window you are viewing to its parent folder in place. On the desktop, it opens the parent folder in a new window.
- In the app, "Apply to Current Window", "Import from Current Window", and "New Preset from Current Finder Window" work on the frontmost Finder window.

## How it works

- The Finder extension only builds the right-click menu and sends your choice to the app as a request. The app, which holds the permissions, controls Finder.
- Recent versions of Finder do not reflect sorting, list column visibility, or background color changed through AppleScript. The app therefore combines two methods.
  - AppleScript: view style, icon and text size, label position, previews, and other settings that are reflected
  - UI scripting (System Events): clicks View → Sort By to sort, and turns on "Always open in … view" in View Options. Menus are found by position, keyboard shortcut, and their Korean or English names.
- Finder does not remember the view style and sorting of a folder unless "Always open in … view" is on; it follows the last view used instead. Turning this option on is what makes settings stick per folder.
- A closed folder is opened briefly, configured, and closed. For a folder handled for the first time, or one whose view style changes, Finder does not save the first round of values, so the preset is applied once more.
- Presets are stored in `~/Library/Application Support/FinderPresets/presets.json`, shared by the app and the Finder extension.

## Known limitations

- If the macOS language is neither Korean nor English, the Sort By menu cannot be found and applying fails.
- Because the app launches briefly when you apply from the right-click menu, macOS may show a "Background app running" notification.
- While applying, the target folder window comes to the front and the View Options window appears briefly. Using Finder during this time may apply settings to a different window.
- Each folder takes about 5 seconds. A folder handled for the first time, or one whose view style changes, is applied twice and takes about 10 seconds. Changing the view style of 20 folders takes about 3 minutes.
- If the display turns off while applying, the View Options window cannot be found and applying fails.
- Sort direction follows Finder's default: dates and sizes from largest, names in alphabetical order.
- List view column visibility and background color are not supported.

## Testing

Results checked on a MacBook Pro 14 (M5, macOS 27.2) with v1.0–1.4.0. Applying and reading settings were checked by running the same code as the app from the command line, and the right-click menu and app buttons were checked by actually clicking them.

### Done

- [x] After applying 6 different presets to closed folders and open windows, view style, sorting, and icon/list/column view options are kept when the folder is reopened
- [x] Applying to one folder leaves other folders' settings unchanged
- [x] All values are saved for folders handled for the first time and when the view style changes
- [x] Sort by Date Modified, Date Added, Date Last Opened, Size, Kind, and Snap to Grid are kept after closing and reopening the folder
- [x] Sorting by Date Modified in list view shows newest first in Finder
- [x] Applying the same preset several times in a row neither closes the window nor reverts the settings
- [x] Specifying a file applies the preset to its containing folder
- [x] Apply to subfolders: applied to every folder in a newly created tree (4 folders including 3 subfolders)
- [x] Reading a folder's current view creates a preset named after the folder
- [x] With Finder switched to English, applying, saving, and applying to subfolders all work (v1.1)
- [x] Changing the language in Settings shows the app window and right-click menu in that language only; the menu bar changes after reopening the app (v1.1)
- [x] With the app closed, choosing a preset from the right-click menu launches the app, applies the preset, and quits (v1.1)
- [x] "Save Current View as Preset…" in the right-click menu brings the name prompt to the front, and the saved preset appears in the app's list immediately (v1.1)
- [x] When applying or saving from the right-click menu, the app's main window does not appear; only the needed dialog does (v1.1.1)
- [x] "Edit Presets…" in the right-click menu opens the app window even when the app is closed (v1.1.1)
- [x] "Apply to Subfolders" in the right-click menu applies to the folder and all 3 subfolders, and the app quits when done (v1.1.1)
- [x] With more than 20 targets including subfolders, an "Apply to 22 folders?" confirmation appears, and nothing is applied if you cancel (v1.1.1)
- [x] Right-clicking a file applies only to its containing folder; selecting two folders and right-clicking applies only to those two (v1.1.1)
- [x] "New Preset from Current Finder Window", "Apply to Current Window", and "Import from Current Window" in the app work on the frontmost Finder window (v1.1.1)
- [x] Gallery view presets and sorting in folders with "Use Groups" on ("Sort Groups By") are applied (v1.1.1)
- [x] When a permission is missing, a notice tells you where to turn it on (v1.1.1)
- [x] With the language set to English, the confirmation and permission notices are shown only in English without being cut off (v1.1.1)
- [x] With the app closed, saving with "Save Current View as Preset…" in the right-click menu saves the preset and the app quits (v1.1.1)
- [x] With the app window open, applying or saving from the right-click menu keeps the window open and the app running (v1.1.1)
- [x] With only the app window closed, "Edit Presets…" makes the running app show its window again (v1.1.1)
- [x] Right-clicking empty space in a subfolder window in icon view and choosing "Match Parent Folder" changes it to the parent's list view and Date Modified sorting. Targeting a file changes the folder that contains it (v1.3.0)
- [x] Right-clicking empty space in the window of a Korean-named folder created in Finder and choosing "Go to Enclosing Folder" moves the same window to the parent folder without opening a new one, and the app quits (v1.4.0)
- [x] Applying to 3 folders shows the progress window without a confirmation and applies to all 3 (v1.4.0)
- [x] Applying to 8 folders shows an "Apply to 8 folders? … about 1 min 20 sec" confirmation, and Cancel during progress stops after the current folder (v1.4.0)
- [x] Errors that end with a guidance message, such as going up from the top of a disk, have no report button; an unexpected error, such as applying to a missing folder, shows an error code and a "Report on GitHub" button. The button opens a new issue page filled in with the app version, macOS version, and error message (v1.4.0)
- [x] Reapplying the same view to 20 folders takes about 93 seconds; changing the view style takes about 192 seconds (display on, median) (v1.4.0)

## License and disclaimer

This project is distributed under [CC BY-ND 4.0](LICENSE). You may copy and redistribute it unmodified, including for commercial purposes, as long as you give credit (the author NUNNOO58 and this repository). You may not distribute modified versions.

This is an unofficial personal project and is not affiliated with Apple. macOS and Finder are trademarks of Apple Inc. and are used in this repository only to describe the supported environment and features.

This software is provided "as is," without warranty of any kind. The author is not responsible for any problems arising from the use of this app, including changes to folder settings. Please use it at your own discretion. The English text of the [LICENSE](LICENSE) file is legally authoritative.

## Contributing

This repository does not accept pull requests. Please report bugs or send suggestions via [Issues](../../issues). If an unexpected error occurs, you can report it right away with "Report on GitHub" in the error window.
