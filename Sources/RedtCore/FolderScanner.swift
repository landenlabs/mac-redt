// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

/// Thread-safe cancel / pause flags shared between the UI and a worker.
/// Workers call waitIfPaused() at safe points; cancel() also wakes paused workers.
public final class CancelToken: @unchecked Sendable {
    private let cond = NSCondition()
    private var cancelled = false
    private var paused = false
    public init() {}

    public func cancel() {
        cond.lock(); cancelled = true; cond.broadcast(); cond.unlock()
    }
    public var isCancelled: Bool { cond.lock(); defer { cond.unlock() }; return cancelled }

    public func pause() { cond.lock(); paused = true; cond.unlock() }
    public func resume() { cond.lock(); paused = false; cond.broadcast(); cond.unlock() }
    public var isPaused: Bool { cond.lock(); defer { cond.unlock() }; return paused }

    /// Block the calling worker while paused (returns at once if cancelled).
    public func waitIfPaused() {
        cond.lock()
        while paused && !cancelled { cond.wait() }
        cond.unlock()
    }
}

/// Scans directory trees for folders that are empty or contain only trash files.
/// Sub-folders are scanned in parallel. Each empty folder (other than a root) is passed
/// to the onEmptyFolder callback, which is invoked on a worker thread.
/// Children are always reported before their parent.
public final class FolderScanner: @unchecked Sendable {
    public var maxDepth = 100
    public var ignoreHiddenFolders = false
    public var keepSystemFolders = true
    /// Skip .app, .bundle, .framework ... Deleting empty folders inside a package can break it
    /// (for example invalidate an app's code signature).
    public var skipPackages = true
    /// Case-insensitive substrings; a sub-folder whose full path contains one is not scanned.
    public var ignoreFolders: [String] = []

    /// (folder, hasTrashFiles, attributes)
    public typealias EmptyHandler = (URL, Bool, FolderAttrs) -> Void

    private let matcher: TrashMatcher
    private let onEmptyFolder: EmptyHandler
    private var token = CancelToken()
    private var ignoreLower: [String] = []

    private let lock = NSLock()
    private var _folderCount = 0, _emptyCount = 0, _ignoredCount = 0
    private var _currentFolder = ""

    public var folderCount: Int { locked { _folderCount } }
    public var emptyCount: Int { locked { _emptyCount } }
    public var ignoredCount: Int { locked { _ignoredCount } }
    /// Most recently visited folder (for status display only).
    public var currentFolder: String { locked { _currentFolder } }

    static let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .fileSizeKey]
    static let keySet = Set(keys)

    public init(matcher: TrashMatcher, onEmptyFolder: @escaping EmptyHandler) {
        self.matcher = matcher
        self.onEmptyFolder = onEmptyFolder
    }

    public func scan(roots: [URL], cancel: CancelToken) {
        token = cancel
        ignoreLower = ignoreFolders.map { $0.lowercased() }
        for root in roots {
            if token.isCancelled { break }
            _ = scanFolder(root, depth: 1)
        }
    }

    /// - Returns: true if the folder contains nothing but trash files and empty sub-folders.
    private func scanFolder(_ dir: URL, depth: Int) -> Bool {
        token.waitIfPaused()
        if depth > maxDepth || token.isCancelled { return false }
        locked { _folderCount += 1; _currentFolder = dir.path }

        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: FolderScanner.keys, options: [])
        } catch {
            return false    // Unreadable folder - never delete it.
        }

        var hasTrash = false
        var hasRealFiles = false
        var subDirs = [URL]()
        for entry in entries {
            guard let rv = try? entry.resourceValues(forKeys: FolderScanner.keySet) else {
                hasRealFiles = true     // Play safe: unreadable means keep.
                continue
            }
            if rv.isSymbolicLink == true {
                hasRealFiles = true     // Links are content: never follow or delete.
            } else if rv.isDirectory == true {
                if skipPackages && rv.isPackage == true {
                    hasRealFiles = true
                    locked { _ignoredCount += 1 }
                } else {
                    // Build from our own path: contentsOfDirectory may return a different
                    // spelling of the parent (e.g. /var vs /private/var).
                    subDirs.append(dir.appendingPathComponent(entry.lastPathComponent, isDirectory: true))
                }
            } else if !hasRealFiles {     // Once a real file is found, the rest don't matter.
                if matcher.isTrash(name: entry.lastPathComponent, size: rv.fileSize ?? 1) {
                    hasTrash = true
                } else {
                    hasRealFiles = true
                }
            }
        }

        let nonEmpty = Counter()
        DispatchQueue.concurrentPerform(iterations: subDirs.count) { i in
            let sub = subDirs[i]
            if isIgnored(sub) || !scanFolder(sub, depth: depth + 1) {
                nonEmpty.increment()
            }
        }

        let isEmpty = !hasRealFiles && nonEmpty.value == 0 && !token.isCancelled
        if isEmpty && depth > 1 {
            locked { _emptyCount += 1 }
            onEmptyFolder(dir, hasTrash, FolderAttrs.read(dir))
        }
        return isEmpty
    }

    private func isIgnored(_ dir: URL) -> Bool {
        var ignore = false
        if !ignoreLower.isEmpty {
            let path = dir.path.lowercased()
            ignore = ignoreLower.contains { path.contains($0) }
        }
        if !ignore && (ignoreHiddenFolders || keepSystemFolders) {
            let attrs = FolderAttrs.read(dir)
            ignore = (ignoreHiddenFolders && attrs.contains(.hidden))
                || (keepSystemFolders && attrs.contains(.system))
        }
        if ignore { locked { _ignoredCount += 1 } }
        return ignore
    }

    @discardableResult
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body()
    }
}

/// Small thread-safe counter.
public final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    public init() {}
    public func increment() { lock.lock(); n += 1; lock.unlock() }
    public var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}
