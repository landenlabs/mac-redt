# mac-redt

### macOS Remove Empty Directories with Trash (Dec-2026)

Swift / SwiftUI port of the Windows C# program
[cs-redt](https://github.com/landenlabs/cs-redt).

## Author / credits

Author: Dennis Lang 2009-2026  https://landenlabs.com

Based on RED by Jonas John (http://www.jonasjohn.de/), GPL.

## Description

Scans one or more folders for directories that are empty, or that only contain
"trash" files listed in the Settings tab (for example `.DS_Store`, `._*`, `*.tmp`).
Empty folders are shown in a tree (red = will be deleted, gray = will not be
touched, blue = protected) with an icon legend and counts. You can delete all of
them, one branch, or ones you pick in the EmptyDirs list.

### Features
* Trash file patterns: exact names, `*` wildcards, or `/regex/` (one per line, case-insensitive)
* Zero-length files can count as trash
* Skip folders by path substring (permanent), or protect folders for this session
* Tree view with legend filter, or a sortable/filterable list view (EmptyDirs tab)
* Delete All, Branch, or selected directories. Deepest folders go first; each folder
  is checked again just before removal, and the final removal is a non-recursive `rmdir`
* **Move to Trash** (default) so deletes can be undone from the Finder Trash
* Mac-specific safety: never follows symlinks, skips package contents (`.app`, ...) by
  default, and keeps system / Finder-Locked / SIP-protected folders by default
* Log file (default `~/Library/Logs/redt.log`)
* Drop folders on the window or Dock icon, or pass them on the command line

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

## Build

Requires macOS 13+ and the Swift toolchain (Xcode or Command Line Tools).

```
./build_app.sh          # release build, installs /Applications/MacRedt.app and opens it
swift test              # unit tests for the scanner / matcher / deleter
swift run MacRedt       # quick debug run without a bundle
```

`INSTALL_DIR=~/Applications ./build_app.sh` installs somewhere else; `NO_OPEN=1` skips launching.

## Layout

```
Sources/RedtCore/   TrashMatcher, FolderScanner, FolderDeleter, FolderAttrs (no UI, tested)
Sources/MacRedt/    SwiftUI app: Scan, Settings, EmptyDirs, About tabs
Tests/RedtCoreTests
Packaging/          Info.plist template and AppIcon.icns
```
