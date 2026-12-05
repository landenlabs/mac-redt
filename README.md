<table border="0">
  <tr>
    <td>
      <!-- VERSION -->v1.0.0
      <!-- DATE -->05-Dec-2026<br>
      macOS<br>
      <a href="https://landenlabs.com">Home</a>
    </td>
    <td>
      <a href="https://landenlabs.com">
        <img src="screens/landenlabs.webp" width="300" alt="LanDen Labs">
      </a>
    </td>
  </tr>
</table>

# mac-redt (RED/T)

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/license-Apache-green)

**Remove Empty Directories with Trash** for macOS. RED/T scans one or more folders for directories that are empty, or that only contain "trash" files such as `.DS_Store`, `._*` or `*.tmp`. It shows them in a tree with an icon legend and counts, and lets you delete all of them, one branch, or ones you pick from a list. By default folders are moved to the Finder Trash, so a delete can be undone.

This is a Swift / SwiftUI port of the Windows C# program [cs-redt](https://github.com/landenlabs/cs-redt), which is based on RED by Jonas John.

**By [LanDen Labs](https://github.com/landenlabs) (2009-2026)**

---

## Screenshots

**Scan tab at launch.** Pick or drop one or more folders, then press Scan. The icon legend lists folder types and the color key.

![Scan tab at launch](screens/launch.png)

**Scan results.** Empty folders are shown in a tree. Red folders will be deleted, and the legend shows a count for each type.

![Scan results tree](screens/scan.png)

**EmptyDirs tab.** A sortable list of the empty folders with a regex filter. You can ignore or trash the rows you select.

![EmptyDirs list](screens/emptydirs.png)

**Settings tab.** General options, trash file patterns, folders to skip, scan limits and the log file location.

![Settings tab](screens/settings.png)

**About tab.** Version, links, usage hints and credits.

![About tab](screens/about.png)

---

## Features

- **Trash file patterns.** Exact names, `*` wildcards, or `/regex/`, one per line, case-insensitive.
- **Zero-length files** can count as trash.
- **Skip folders** by path substring (permanent), or protect folders for this session only.
- **Tree view** with a legend filter, or a sortable, filterable list view (EmptyDirs tab).
- **Delete All, Branch, or selected directories.** The deepest folders go first. Each folder is checked again just before removal, and the final removal is a non-recursive `rmdir`.
- **Move to Trash** (default), so deletes can be undone from the Finder Trash.
- **Mac-specific safety.** Symlinks are never followed. Package contents (`.app`, `.bundle`, ...) are skipped by default. System, Finder-Locked and SIP-protected folders are kept by default.
- **Log file**, by default `~/Library/Logs/redt.log`.
- **Drop folders** on the window or the Dock icon, or pass them on the command line.

---

## Requirements

- macOS 13 Ventura or later
- Xcode 15+ / Swift 5.9+ (to build from source)
- Full Disk Access (optional), only needed to scan protected locations

---

## Installation

### Build from source

```bash
git clone https://github.com/landenlabs/mac-redt.git
cd mac-redt
./build_app.sh
```

This builds a release binary, packages it as `MacRedt.app`, installs it to `/Applications` and launches it. Set `INSTALL_DIR` to install somewhere else (`INSTALL_DIR=~/Applications ./build_app.sh`), or `NO_OPEN=1` to skip launching.

A real `.app` bundle is needed for the Dock icon, for dropping folders on the icon, and for granting Full Disk Access in System Settings › Privacy & Security.

---

## Usage

1. On the **Scan** tab, type one or more folders (separate several with `;`), press **Browse...**, or drop folders on the window.
2. Press **Scan folders**. Red folders will be deleted, gray folders will not be touched, and blue folders are protected.
3. Press **Trash folders (N)** to remove them all, or right-click a folder to work on just that branch.

### On the tree

| Action | Result |
|--------|--------|
| **Double-click a folder** | Open it in Finder |
| **Click a type in the Icon Legend** | Expand only the branches of that type |
| **Right-click a folder** | Open folder, Delete folders on branch, Protect (once or every time), Unprotect, Make folder(s) writeable, Expand all, Collapse all |
| **Show Log** | Open the log file |

### Windows to macOS mapping

| Windows (cs-redt)               | macOS (mac-redt)                                           |
|---------------------------------|------------------------------------------------------------|
| Hidden attribute                | Name starts with `.` or Finder hidden flag                 |
| System attribute ("Locked")     | Finder Locked (uchg), SIP restricted, `/System`, `/usr`... |
| ReadOnly attribute              | Folder not writable by you                                 |
| Junction / reparse point        | Symbolic link (never followed or deleted)                  |
| Run as Admin                    | Grant Full Disk Access in System Settings                  |
| Explorer context menu           | Drop folders on the Dock icon                              |
| `red.config` XML                | UserDefaults `com.landenlabs.macredt`                      |

---

## Building from Source

```bash
swift build                 # debug build
swift test                  # unit tests for the scanner / matcher / deleter (RedtCore)
swift run MacRedt           # quick debug run without a bundle
./build_app.sh              # release .app, installed to /Applications and launched
```

---

## Project Structure

```
mac-redt/
├── Package.swift
├── Sources/
│   ├── RedtCore/                   # Pure Swift, no UI — unit tested
│   │   ├── TrashMatcher.swift      # Trash file patterns: names, wildcards, /regex/
│   │   ├── FolderScanner.swift     # Finds empty / trash-only folders
│   │   ├── FolderDeleter.swift     # Deepest-first delete or move to Trash, re-checked before removal
│   │   └── FolderAttrs.swift       # Hidden, system (locked / SIP) and read-only attributes
│   └── MacRedt/
│       ├── RedtApp.swift           # App entry, window, folder drops
│       ├── ScanModel.swift         # Scan / delete state and actions
│       ├── ScanView.swift          # Scan tab: tree, icon legend, buttons
│       ├── EmptyDirsView.swift     # EmptyDirs tab: sortable, filterable list
│       ├── SettingsView.swift      # Settings tab
│       ├── AboutView.swift         # About tab
│       ├── AppSettings.swift       # UserDefaults-backed settings
│       ├── FolderIcon.swift        # Legend icons and colors
│       ├── RedtLog.swift           # Log file
│       └── Version.swift
├── Tests/RedtCoreTests/            # XCTest: matcher, scanner, deleter
├── Packaging/                      # Info.plist template, AppIcon.icns
├── screens/                        # README screenshots
└── build_app.sh / run.sh           # Build + install .app bundle
```

---

## Settings and Log

Settings are saved to UserDefaults under `com.landenlabs.macredt` on every change. **Restore Defaults** on the Settings tab resets them. Scan and delete activity is written to the log file, by default `~/Library/Logs/redt.log` (changeable on the Settings tab).

---

## Privacy

No network access, accounts, analytics or tracking. RED/T only reads the folders you choose to scan, removes the empty folders you tell it to, and writes its settings and log file.

---

## License

Apache © [LanDen Labs](https://github.com/landenlabs) 2026

Based on RED (Remove Empty Directories) © 2006-2007 [Jonas John](http://www.jonasjohn.de/), released under the GPL.
