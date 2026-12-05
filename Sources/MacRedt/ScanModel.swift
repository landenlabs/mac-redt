// Copyright (c) 2026 LanDen Labs - Dennis Lang
import AppKit
import Combine
import Foundation
import RedtCore

enum RunState { case idle, scanning, deleting }

enum MainTab: Hashable { case scan, settings, emptyDirs, about }

/// Legend / tree icon categories (same set as the Windows version).
enum IconKind: String, CaseIterable, Identifiable {
    case root, folder, trash, hidden, hiddenTrash, locked, lockedTrash, readonly, readonlyTrash
    case warning, protected, deleted

    var id: String { rawValue }

    static let typeKinds: [IconKind] = [.root, .folder, .trash, .hidden, .hiddenTrash, .locked, .lockedTrash, .readonly, .readonlyTrash]
    static let statusKinds: [IconKind] = [.warning, .protected, .deleted]

    var label: String {
        switch self {
        case .root: return "Root folder"
        case .folder: return "Default folder"
        case .trash: return "Contains trash"
        case .hidden: return "Hidden folder"
        case .hiddenTrash: return "Hidden trash"
        case .locked: return "Locked/System folder"
        case .lockedTrash: return "Locked/System trash"
        case .readonly: return "Readonly folder"
        case .readonlyTrash: return "Readonly trash"
        case .warning: return "Could not delete"
        case .protected: return "Protected folder"
        case .deleted: return "Deleted folder"
        }
    }
}

enum RowColor { case normal, willDelete, untouched, protected }

/// Per tree-node state. Only touched on the main thread.
final class FolderNode {
    let path: String
    let url: URL
    let name: String
    weak var parent: FolderNode?
    private(set) var children: [FolderNode] = []
    private var childrenSorted = true

    var isRoot = false, isEmpty = false, hasTrash = false, deletable = false
    var isProtected = false, deleted = false, failed = false
    var attrs: FolderAttrs = []
    var baseKind: IconKind = .folder
    var kind: IconKind?             // Kind currently counted in the legend.
    var isExpanded = false
    var modDate: Date?             // Set for empty folders only.

    var willDelete: Bool { deletable && !isProtected && !deleted }

    init(url: URL, isRoot: Bool) {
        self.url = url
        self.path = url.path
        self.name = isRoot ? url.path : url.lastPathComponent
        self.isRoot = isRoot
    }

    func addChild(_ child: FolderNode) {
        child.parent = self
        children.append(child)
        childrenSorted = false
    }

    var sortedChildren: [FolderNode] {
        if !childrenSorted {
            children.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            childrenSorted = true
        }
        return children
    }

    func isUnder(_ base: FolderNode) -> Bool {
        path == base.path || path.hasPrefix(base.path.hasSuffix("/") ? base.path : base.path + "/")
    }
}

/// Value snapshot of a visible tree row so SwiftUI notices every change.
struct TreeRow: Identifiable, Equatable {
    let id: String
    let name: String
    let depth: Int
    let kind: IconKind
    let color: RowColor
    let hasChildren: Bool
    let isExpanded: Bool
    let modified: String?         // "Nov 12 2026", empty/trash folders only.
}

/// Row for the EmptyDirs table.
struct EmptyDirRow: Identifiable {
    let id: String
    var path: String { id }
    let name: String
    let modDate: Date
    let createDate: Date
    let category: String
    let failed: Bool
}

/// Message posted from a worker thread to the main thread.
private enum FolderEvent {
    case found(URL, Bool, FolderAttrs)
    case deleted(URL)
    case failed(URL)
}

private final class EventQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var items = [FolderEvent]()
    func push(_ e: FolderEvent) { lock.lock(); items.append(e); lock.unlock() }
    func drain() -> [FolderEvent] {
        lock.lock(); defer { lock.unlock() }
        let out = items
        items.removeAll(keepingCapacity: true)
        return out
    }
}

@MainActor
final class ScanModel: ObservableObject {
    let settings: AppSettings
    let log = RedtLog()

    @Published var folderText: String { didSet { settings.folder = folderText } }
    @Published private(set) var rows: [TreeRow] = []
    @Published private(set) var counts: [IconKind: Int] = [:]
    @Published private(set) var state: RunState = .idle
    @Published var statusText = "Press Scan to start search..."
    @Published private(set) var progressDone = 0
    @Published private(set) var progressTotal = 0
    @Published private(set) var hasScanned = false
    @Published private(set) var deletableCount = 0
    @Published private(set) var emptyListVersion = 0
    @Published var selectedNodeID: String?
    @Published var selectedTab: MainTab = .scan
    @Published var alertMessage: String?
    @Published private(set) var cancelling = false
    @Published private(set) var isPaused = false

    private var nodes: [String: FolderNode] = [:]
    private var roots: [FolderNode] = []
    private(set) var emptyFolders: [FolderNode] = []

    private let events = EventQueue()
    private var timer: Timer?
    private var cancelToken: CancelToken?
    private var scanner: FolderScanner?
    private var bag = Set<AnyCancellable>()

    init(settings: AppSettings) {
        self.settings = settings
        folderText = settings.folder
        for kind in IconKind.allCases { counts[kind] = 0 }

        settings.$logFile
            .sink { [log] path in log.setPath(path) }
            .store(in: &bag)
        // Attribute rules changed: re-evaluate which folders would be deleted.
        settings.$keepSystemFolders.combineLatest(settings.$deleteReadonly)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.reclassifyAll() }
            .store(in: &bag)

        let args = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-") }
        if !args.isEmpty {
            folderText = args.map { URL(fileURLWithPath: $0).standardizedFileURL.path }.joined(separator: ";")
        }
    }

    var isIdle: Bool { state == .idle }

    // MARK: - Folders input

    func setFolders(_ urls: [URL]) {
        let dirs = urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        guard !dirs.isEmpty else { return }
        folderText = dirs.map(\.path).joined(separator: ";")
        selectedTab = .scan
    }

    func browseFolders() {
        let panel = NSOpenPanel()
        panel.message = "Please select the folder(s) that you want to be cleaned"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        if let first = folderText.split(separator: ";").first {
            panel.directoryURL = URL(fileURLWithPath: String(first))
        }
        if panel.runModal() == .OK {
            setFolders(panel.urls)
        }
    }

    // MARK: - Background task plumbing

    private func setState(_ newState: RunState) {
        state = newState
        cancelling = false
        isPaused = false
        if newState == .idle {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.drainEvents() }
            }
        }
    }

    private func runInBackground(_ runState: RunState,
                                 work: @escaping @Sendable (CancelToken) -> Void,
                                 doneMessage: @escaping () -> String,
                                 completion: @escaping () -> Void = {}) {
        let token = CancelToken()
        cancelToken = token
        setState(runState)
        DispatchQueue.global(qos: .userInitiated).async {
            work(token)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // Apply the last results, go idle, THEN set the final status.
                    self.drainEvents()
                    self.cancelToken = nil
                    self.setState(.idle)
                    let message = token.isCancelled ? "Process cancelled!" : doneMessage()
                    self.statusText = message
                    self.log.write(message)
                    completion()
                }
            }
        }
    }

    func cancel() {
        cancelToken?.cancel()   // Also wakes a paused scan so it can stop.
        cancelling = true       // Buttons are restored when the task actually stops.
    }

    /// Pause / resume a running scan. Worker threads block at the start of the next folder.
    func togglePause() {
        guard state == .scanning, let token = cancelToken, !cancelling else { return }
        if isPaused {
            token.resume()
            log.write("Scan resumed")
        } else {
            token.pause()
            log.write("Scan paused")
        }
        isPaused = token.isPaused
        drainEvents()
    }

    /// Apply queued worker results to the tree in one batch (every 200ms while busy).
    private func drainEvents() {
        let batch = events.drain()
        if !batch.isEmpty {
            for event in batch {
                switch event {
                case let .found(url, hasTrash, attrs): addEmptyFolder(url, hasTrash: hasTrash, attrs: attrs)
                case let .deleted(url): markDeleteResult(url, deleted: true)
                case let .failed(url): markDeleteResult(url, deleted: false)
                }
            }
            rebuildRows()
        }

        switch state {
        case .scanning:
            if let s = scanner {
                statusText = (isPaused ? "Paused. " : "") + "Found \(s.emptyCount.formatted()) of \(s.folderCount.formatted()), checking: \(s.currentFolder)"
            }
        case .deleting:
            if let p = activeProgress { progressDone = p.value }
            statusText = "Removing empty folders (\(progressDone.formatted())/\(progressTotal.formatted()))..."
        case .idle:
            break
        }
    }

    // MARK: - Scan

    func scan() {
        guard isIdle else { return }

        var rootURLs = [URL]()
        for raw in folderText.split(separator: ";") {
            let path = (raw.trimmingCharacters(in: .whitespaces) as NSString).expandingTildeInPath
            if path.isEmpty { continue }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                let url = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
                if !rootURLs.contains(url) { rootURLs.append(url) }
            } else {
                showMessage("The directory you picked is not a folder or does not exist!\n\n\(path)")
                log.write("Invalid " + path)
            }
        }
        guard !rootURLs.isEmpty else { return }
        let scanRoots = rootURLs

        let matcher = makeMatcher()
        folderText = scanRoots.map(\.path).joined(separator: ";")
        resetResults()
        scanRoots.forEach(addRootNode)
        rebuildRows()

        let queue = events
        let scanner = FolderScanner(matcher: matcher) { url, hasTrash, attrs in
            queue.push(.found(url, hasTrash, attrs))
        }
        scanner.maxDepth = settings.maxDepth
        scanner.ignoreHiddenFolders = settings.ignoreHiddenFolders
        scanner.keepSystemFolders = settings.keepSystemFolders
        scanner.skipPackages = settings.skipPackages
        scanner.ignoreFolders = TrashMatcher.splitLines(settings.ignoreFolders)
        self.scanner = scanner

        log.write("Find Started on " + folderText)
        statusText = "Searching empty folders..."
        runInBackground(.scanning,
            work: { token in scanner.scan(roots: scanRoots, cancel: token) },
            doneMessage: {
                "Found \(scanner.emptyCount.formatted()) empty folders (checked \(scanner.folderCount.formatted()) folders), ignored \(scanner.ignoredCount.formatted())"
            },
            completion: { [weak self] in
                self?.hasScanned = true
                self?.emptyListVersion += 1
            })
    }

    private func makeMatcher() -> TrashMatcher {
        let matcher = TrashMatcher(patternLines: settings.ignoreFiles, zeroLengthIsTrash: settings.zeroLengthIsTrash)
        for warning in matcher.warnings {
            log.write("Ignore files: " + warning)
        }
        return matcher
    }

    private func resetResults() {
        nodes.removeAll()
        roots.removeAll()
        emptyFolders.removeAll()
        selectedNodeID = nil
        for kind in IconKind.allCases { counts[kind] = 0 }
    }

    private func addRootNode(_ url: URL) {
        guard nodes[url.path] == nil else { return }
        let node = FolderNode(url: url, isRoot: true)
        node.isExpanded = true
        node.attrs = FolderAttrs.read(url)
        roots.append(node)
        nodes[node.path] = node
        classify(node)
        applyVisual(node)
    }

    /// Find the tree node for a folder, creating it (and missing parents) as non-empty.
    private func findOrCreateNode(_ url: URL) -> FolderNode {
        if let node = nodes[url.path] { return node }

        let node = FolderNode(url: url, isRoot: false)
        node.attrs = FolderAttrs.read(url)
        classify(node)
        applyVisual(node)

        let parentURL = url.deletingLastPathComponent()
        if parentURL.path != url.path {
            findOrCreateNode(parentURL).addChild(node)
        } else {
            roots.append(node)
        }
        nodes[node.path] = node
        return node
    }

    private func addEmptyFolder(_ url: URL, hasTrash: Bool, attrs: FolderAttrs) {
        let node = findOrCreateNode(url)
        node.isEmpty = true
        node.hasTrash = hasTrash
        node.modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        node.attrs = attrs
        classify(node)
        applyVisual(node)
        emptyFolders.append(node)

        var p = node.parent
        while let parent = p, !parent.isExpanded {
            parent.isExpanded = true
            p = parent.parent
        }
    }

    // MARK: - Classify / legend

    /// Recompute a folder's type icon and delete eligibility from its attributes.
    private func classify(_ node: FolderNode) {
        if node.isRoot {
            node.baseKind = .root
            return
        }
        let trash = node.hasTrash
        node.baseKind = trash ? .trash : .folder
        node.deletable = node.isEmpty

        if node.attrs.contains(.hidden) {
            node.baseKind = trash ? .hiddenTrash : .hidden
        }
        if node.attrs.contains(.system) {
            node.baseKind = trash ? .lockedTrash : .locked
            node.deletable = node.deletable && !settings.keepSystemFolders
        }
        if node.attrs.contains(.readonly) {
            node.baseKind = trash ? .readonlyTrash : .readonly
            node.deletable = node.deletable && settings.deleteReadonly
        }
    }

    /// The ONLY place a node's icon changes, so the legend counters always equal
    /// the number of nodes showing each icon.
    private func applyVisual(_ node: FolderNode) {
        let kind: IconKind = node.isProtected ? .protected
            : node.deleted ? .deleted
            : node.failed ? .warning
            : node.baseKind
        guard node.kind != kind else { return }
        if let old = node.kind { counts[old, default: 0] -= 1 }
        counts[kind, default: 0] += 1
        node.kind = kind
    }

    private func reclassifyAll() {
        guard isIdle else { return }
        for node in nodes.values {
            classify(node)
            applyVisual(node)
        }
        rebuildRows()
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d yyyy"
        return f
    }()

    static func formatDay(_ date: Date) -> String { dayFormatter.string(from: date) }

    private func rowColor(_ node: FolderNode) -> RowColor {
        if node.isProtected { return .protected }
        if node.isRoot { return .normal }
        return node.willDelete ? .willDelete : .untouched
    }

    private func rebuildRows() {
        var out = [TreeRow]()
        out.reserveCapacity(rows.count + 16)
        func visit(_ node: FolderNode, _ depth: Int) {
            out.append(TreeRow(id: node.path, name: node.name, depth: depth, kind: node.kind ?? node.baseKind,
                               color: rowColor(node), hasChildren: !node.children.isEmpty,
                               isExpanded: node.isExpanded,
                               modified: node.isEmpty ? node.modDate.map(ScanModel.formatDay) : nil))
            if node.isExpanded {
                for child in node.sortedChildren { visit(child, depth + 1) }
            }
        }
        for root in roots { visit(root, 0) }
        rows = out
        deletableCount = emptyFolders.reduce(0) { $0 + ($1.willDelete ? 1 : 0) }
    }

    // MARK: - Tree expand / collapse

    func node(_ id: String?) -> FolderNode? {
        id.flatMap { nodes[$0] }
    }

    func toggleExpand(_ id: String) {
        guard let node = nodes[id] else { return }
        node.isExpanded.toggle()
        rebuildRows()
    }

    func expandAll() {
        for node in nodes.values { node.isExpanded = true }
        rebuildRows()
    }

    func collapseAll() {
        for node in nodes.values { node.isExpanded = node.isRoot }
        rebuildRows()
    }

    /// Legend click: show only the branches holding folders of this kind.
    func expandOnly(_ kind: IconKind?) {
        guard let kind, kind != .root else {
            expandAll()
            return
        }
        for node in nodes.values { node.isExpanded = false }
        @discardableResult
        func mark(_ node: FolderNode) -> Bool {
            var expanded = false
            for child in node.children where mark(child) { expanded = true }
            if expanded || node.kind == kind {
                node.isExpanded = true
                return true
            }
            return false
        }
        for root in roots {
            mark(root)
            root.isExpanded = true
        }
        rebuildRows()
    }

    // MARK: - Delete

    func deleteAll() {
        startDelete(emptyFolders)
    }

    func deleteBranch(_ id: String?) {
        guard let branch = node(id) else { return }
        startDelete(emptyFolders.filter { $0.isUnder(branch) })
    }

    func deleteFolders(ids: Set<String>) {
        startDelete(ids.compactMap { nodes[$0] })
    }

    private func startDelete(_ candidates: [FolderNode]) {
        guard isIdle else { return }

        // Snapshot on the main thread; deepest paths first so children go before parents.
        let targets = candidates
            .filter(\.willDelete)
            .map(\.url)
            .sorted { $0.path.count > $1.path.count }
        guard !targets.isEmpty else { return }

        let moveToTrash = settings.moveToTrash
        if !moveToTrash && !confirm("Permanently delete \(targets.count.formatted()) empty folders?",
                                    info: "Move to Trash is off in Settings, so this cannot be undone.") {
            return
        }

        let matcher = makeMatcher()
        let deleteReadonly = settings.deleteReadonly
        let queue = events
        let log = self.log
        let progress = Counter()
        let deletedCount = Counter(), failedCount = Counter()
        deleteProgressReset(progress, total: targets.count)
        statusText = "Removing empty folders..."

        runInBackground(.deleting,
            work: { token in
                for url in targets {
                    if token.isCancelled { break }
                    let ok = FolderDeleter.tryDelete(url, matcher: matcher, deleteReadonly: deleteReadonly,
                                                     moveToTrash: moveToTrash, log: log.write)
                    (ok ? deletedCount : failedCount).increment()
                    queue.push(ok ? .deleted(url) : .failed(url))
                    progress.increment()
                }
            },
            doneMessage: {
                "RED/T \(moveToTrash ? "trashed" : "deleted") \(deletedCount.value.formatted()) directories for you! (failed \(failedCount.value.formatted()))"
            },
            completion: { [weak self] in
                guard let self else { return }
                self.progressDone = self.progressTotal
                self.log.close()
                self.emptyListVersion += 1
            })
    }

    private var activeProgress: Counter?
    private func deleteProgressReset(_ counter: Counter, total: Int) {
        activeProgress = counter
        progressTotal = total
        progressDone = 0
    }

    private func markDeleteResult(_ url: URL, deleted: Bool) {
        guard let node = nodes[url.path] else { return }
        node.deleted = deleted
        node.failed = !deleted
        applyVisual(node)
        if state == .deleting, let p = activeProgress { progressDone = p.value }
    }

    // MARK: - Tree context menu actions

    func openInFinder(_ id: String?) {
        guard let node = node(id) else { return }
        openInFinder(node.url)
    }

    func openInFinder(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url.deletingLastPathComponent()])
        }
    }

    /// Protect a folder and its ancestors for this session.
    func protectOnce(_ id: String?) {
        var n = node(id)
        while let node = n {
            node.isProtected = true
            applyVisual(node)
            n = node.parent
        }
        rebuildRows()
    }

    /// Remove protection from a folder and its descendants.
    func unprotect(_ id: String?) {
        guard let start = node(id) else { return }
        func clear(_ node: FolderNode) {
            node.isProtected = false
            applyVisual(node)
            node.children.forEach(clear)
        }
        clear(start)
        rebuildRows()
    }

    /// Add folder to the permanent ignore list (settings tab).
    func protectAlways(_ id: String?) {
        guard let node = node(id) else { return }
        var text = settings.ignoreFolders
        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
        settings.ignoreFolders = text + node.path
        protectOnce(id)
        selectedTab = .settings
    }

    func makeWritable(_ id: String?, recurse: Bool) {
        guard let start = node(id) else { return }
        func fix(_ node: FolderNode) {
            if !node.isProtected && !node.deleted
                && (node.attrs.contains(.readonly) || node.attrs.contains(.system)) {
                if let err = FolderDeleter.makeWritable(node.path) {
                    statusText = err
                    log.write("Make Writable \(node.path) \(err)")
                }
                node.attrs = FolderAttrs.read(node.url)
                classify(node)
                applyVisual(node)
            }
            if recurse { node.children.forEach(fix) }
        }
        fix(start)
        rebuildRows()
    }

    // MARK: - EmptyDirs list

    func emptyDirRows(filter: String) throws -> [EmptyDirRow] {
        let regex = try NSRegularExpression(pattern: filter.isEmpty ? ".*" : filter, options: [.caseInsensitive])
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .creationDateKey]
        var out = [EmptyDirRow]()
        for node in emptyFolders where !node.deleted {
            if out.count >= settings.maxFolders { break }
            let range = NSRange(node.path.startIndex..., in: node.path)
            guard regex.firstMatch(in: node.path, options: [], range: range) != nil else { continue }
            let rv = try? node.url.resourceValues(forKeys: keys)
            var category = node.attrs.description
            if node.hasTrash { category += ", Trash" }
            if node.isProtected { category += ", Protected" }
            if node.failed { category += ", Failed" }
            out.append(EmptyDirRow(id: node.path, name: node.name,
                                   modDate: rv?.contentModificationDate ?? .distantPast,
                                   createDate: rv?.creationDate ?? .distantPast,
                                   category: category, failed: node.failed))
        }
        return out
    }

    /// Drop selected folders from the delete list (for this session).
    func ignoreFolders(ids: Set<String>) {
        emptyFolders.removeAll { ids.contains($0.path) }
        for id in ids {
            guard let node = nodes[id] else { continue }
            node.deletable = false
            applyVisual(node)
        }
        rebuildRows()
    }

    // MARK: - Misc

    func showLog() {
        log.close()
        let path = (settings.logFile as NSString).expandingTildeInPath
        if FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        } else {
            showMessage("Empty log file or invalid log file path, see Settings")
        }
    }

    func showMessage(_ message: String) {
        log.write(message)
        alertMessage = message
    }

    private func confirm(_ message: String, info: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = info
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    func shutdown() {
        cancelToken?.cancel()
        log.close()
    }
}
