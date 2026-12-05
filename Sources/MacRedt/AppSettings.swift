// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

/// User settings, persisted to UserDefaults (com.landenlabs.macredt) on every change.
final class AppSettings: ObservableObject {
    enum Defaults {
        static let folder = NSHomeDirectory()
        static let keepSystemFolders = true
        static let ignoreHiddenFolders = false
        static let zeroLengthIsTrash = true
        static let deleteReadonly = false
        static let skipPackages = true
        static let moveToTrash = true
        static let maxDepth = 100
        static let maxFolders = 10_000
        static let ignoreFiles = """
            .DS_Store
            ._*
            *.tmp
            Thumbs.db
            desktop.ini
            """
        static let ignoreFolders = """
            .git
            .svn
            .Trashes
            .Spotlight-V100
            .fseventsd
            .DocumentRevisions-V100
            .TemporaryItems
            Library/Containers
            Library/Group Containers
            """
        static let logFile = (NSHomeDirectory() as NSString).appendingPathComponent("Library/Logs/redt.log")
    }

    private let store = UserDefaults.standard

    @Published var folder: String { didSet { store.set(folder, forKey: "folder") } }
    @Published var keepSystemFolders: Bool { didSet { store.set(keepSystemFolders, forKey: "keep_system_folders") } }
    @Published var ignoreHiddenFolders: Bool { didSet { store.set(ignoreHiddenFolders, forKey: "dont_scan_hidden_folders") } }
    @Published var zeroLengthIsTrash: Bool { didSet { store.set(zeroLengthIsTrash, forKey: "ignore_0kb_files") } }
    @Published var deleteReadonly: Bool { didSet { store.set(deleteReadonly, forKey: "delete_readonly") } }
    @Published var skipPackages: Bool { didSet { store.set(skipPackages, forKey: "skip_packages") } }
    @Published var moveToTrash: Bool { didSet { store.set(moveToTrash, forKey: "move_to_trash") } }
    @Published var maxDepth: Int { didSet { store.set(maxDepth, forKey: "max_depth") } }
    @Published var maxFolders: Int { didSet { store.set(maxFolders, forKey: "max_folders") } }
    @Published var ignoreFiles: String { didSet { store.set(ignoreFiles, forKey: "ignore_files") } }
    @Published var ignoreFolders: String { didSet { store.set(ignoreFolders, forKey: "ignore_folders") } }
    @Published var logFile: String { didSet { store.set(logFile, forKey: "log_file") } }

    init() {
        let d = store
        folder = d.string(forKey: "folder") ?? Defaults.folder
        keepSystemFolders = d.object(forKey: "keep_system_folders") as? Bool ?? Defaults.keepSystemFolders
        ignoreHiddenFolders = d.object(forKey: "dont_scan_hidden_folders") as? Bool ?? Defaults.ignoreHiddenFolders
        zeroLengthIsTrash = d.object(forKey: "ignore_0kb_files") as? Bool ?? Defaults.zeroLengthIsTrash
        deleteReadonly = d.object(forKey: "delete_readonly") as? Bool ?? Defaults.deleteReadonly
        skipPackages = d.object(forKey: "skip_packages") as? Bool ?? Defaults.skipPackages
        moveToTrash = d.object(forKey: "move_to_trash") as? Bool ?? Defaults.moveToTrash
        maxDepth = AppSettings.clamp(d.object(forKey: "max_depth") as? Int ?? Defaults.maxDepth, 1...1000)
        maxFolders = AppSettings.clamp(d.object(forKey: "max_folders") as? Int ?? Defaults.maxFolders, 1...1_000_000)
        ignoreFiles = d.string(forKey: "ignore_files") ?? Defaults.ignoreFiles
        ignoreFolders = d.string(forKey: "ignore_folders") ?? Defaults.ignoreFolders
        let log = d.string(forKey: "log_file") ?? ""
        logFile = log.isEmpty ? Defaults.logFile : log
    }

    /// Restore everything except the folder list.
    func restoreDefaults() {
        keepSystemFolders = Defaults.keepSystemFolders
        ignoreHiddenFolders = Defaults.ignoreHiddenFolders
        zeroLengthIsTrash = Defaults.zeroLengthIsTrash
        deleteReadonly = Defaults.deleteReadonly
        skipPackages = Defaults.skipPackages
        moveToTrash = Defaults.moveToTrash
        maxDepth = Defaults.maxDepth
        maxFolders = Defaults.maxFolders
        ignoreFiles = Defaults.ignoreFiles
        ignoreFolders = Defaults.ignoreFolders
        logFile = Defaults.logFile
    }

    static func clamp(_ v: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(v, range.lowerBound), range.upperBound)
    }
}
