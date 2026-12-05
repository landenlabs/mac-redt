// Copyright (c) 2026 LanDen Labs - Dennis Lang
import XCTest
@testable import RedtCore

final class TrashMatcherTests: XCTestCase {
    func testNamesWildcardsAndRegex() {
        let m = TrashMatcher(patternLines: ".DS_Store\n  *.tmp \n\n/^~\\$.*\\.docx$/\n", zeroLengthIsTrash: false)
        XCTAssertTrue(m.isTrash(name: ".DS_Store", size: 10))
        XCTAssertTrue(m.isTrash(name: ".ds_store", size: 10))
        XCTAssertTrue(m.isTrash(name: "a.TMP", size: 10))
        XCTAssertTrue(m.isTrash(name: "~$report.docx", size: 10))
        XCTAssertFalse(m.isTrash(name: "a.tmp.txt", size: 10))
        XCTAssertFalse(m.isTrash(name: "report.docx", size: 10))
        XCTAssertTrue(m.warnings.isEmpty)
    }

    func testZeroLength() {
        let m = TrashMatcher(patternLines: "", zeroLengthIsTrash: true)
        XCTAssertTrue(m.isTrash(name: "empty.txt", size: 0))
        XCTAssertFalse(m.isTrash(name: "full.txt", size: 1))
    }

    func testInvalidRegexFallsBackToWildcard() {
        let m = TrashMatcher(patternLines: "/*.tmp$/", zeroLengthIsTrash: false)
        XCTAssertEqual(m.warnings.count, 1)
        XCTAssertTrue(m.isTrash(name: "x.tmp", size: 5))
        XCTAssertFalse(m.isTrash(name: "x.tmpx", size: 5))
    }

    func testDecomposedFileName() {
        let m = TrashMatcher(patternLines: "café.tmp", zeroLengthIsTrash: false)
        XCTAssertTrue(m.isTrash(name: "cafe\u{301}.tmp", size: 5))
    }
}

final class ScannerTests: XCTestCase {
    private var root: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("redt-test-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        // Restore permissions so cleanup works.
        _ = FolderDeleter.makeWritable(root.appendingPathComponent("ro").path)
        try? fm.removeItem(at: root)
    }

    private func dir(_ rel: String) throws -> URL {
        let url = root.appendingPathComponent(rel)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func file(_ rel: String, _ text: String = "data") {
        fm.createFile(atPath: root.appendingPathComponent(rel).path, contents: Data(text.utf8))
    }

    /// Builds:
    ///   empty/                     -> empty
    ///   trashOnly/.DS_Store        -> empty (trash)
    ///   nested/a/b/                -> nested, nested/a, nested/a/b empty
    ///   real/keep.txt              -> not empty
    ///   mixed/keep.txt + sub/      -> mixed not empty, mixed/sub empty
    ///   skip.git/inner/            -> ignored by ".git" substring
    ///   App.app/Contents/          -> package, skipped
    ///   link -> empty              -> symlink, never followed
    private func buildTree() throws {
        _ = try dir("empty")
        _ = try dir("trashOnly"); file("trashOnly/.DS_Store")
        _ = try dir("nested/a/b")
        _ = try dir("real"); file("real/keep.txt")
        _ = try dir("mixed/sub"); file("mixed/keep.txt")
        _ = try dir("skip.git/inner")
        _ = try dir("App.app/Contents")
        try fm.createSymbolicLink(at: root.appendingPathComponent("link"),
                                  withDestinationURL: root.appendingPathComponent("empty"))
    }

    private func scan(_ matcher: TrashMatcher) -> [String: Bool] {
        let lock = NSLock()
        var found = [String: Bool]()
        let scanner = FolderScanner(matcher: matcher) { url, hasTrash, _ in
            lock.lock(); found[url.path] = hasTrash; lock.unlock()
        }
        scanner.ignoreFolders = [".GIT"]
        scanner.scan(roots: [root], cancel: CancelToken())
        return found
    }

    func testScanFindsEmptyAndTrashOnlyFolders() throws {
        try buildTree()
        let found = scan(TrashMatcher(patternLines: ".DS_Store", zeroLengthIsTrash: false))
        let rel = Set(found.keys.map { String($0.dropFirst(root.path.count + 1)) })
        XCTAssertEqual(rel, ["empty", "trashOnly", "nested", "nested/a", "nested/a/b", "mixed/sub"])
        XCTAssertEqual(found[root.appendingPathComponent("trashOnly").path], true)
        XCTAssertEqual(found[root.appendingPathComponent("empty").path], false)
    }

    func testRootIsNeverReported() throws {
        let found = scan(TrashMatcher(patternLines: "", zeroLengthIsTrash: false))
        XCTAssertTrue(found.isEmpty)
    }

    func testDeleteRemovesTrashOnlyFolderAndRefusesRealContent() throws {
        try buildTree()
        let matcher = TrashMatcher(patternLines: ".DS_Store", zeroLengthIsTrash: false)
        var log = [String]()
        let trashOnly = root.appendingPathComponent("trashOnly")
        XCTAssertTrue(FolderDeleter.tryDelete(trashOnly, matcher: matcher, deleteReadonly: false,
                                              moveToTrash: false, log: { log.append($0) }))
        XCTAssertFalse(fm.fileExists(atPath: trashOnly.path))

        let real = root.appendingPathComponent("real")
        XCTAssertFalse(FolderDeleter.tryDelete(real, matcher: matcher, deleteReadonly: false,
                                               moveToTrash: false, log: { log.append($0) }))
        XCTAssertTrue(fm.fileExists(atPath: real.appendingPathComponent("keep.txt").path))

        // Parent with a remaining child folder must not be removed.
        let nested = root.appendingPathComponent("nested")
        XCTAssertFalse(FolderDeleter.tryDelete(nested, matcher: matcher, deleteReadonly: false,
                                               moveToTrash: false, log: { log.append($0) }))
        // Deepest first succeeds all the way up.
        for rel in ["nested/a/b", "nested/a", "nested"] {
            XCTAssertTrue(FolderDeleter.tryDelete(root.appendingPathComponent(rel), matcher: matcher,
                                                  deleteReadonly: false, moveToTrash: false, log: { log.append($0) }))
        }
        XCTAssertFalse(fm.fileExists(atPath: nested.path))
        // The symlink target was not touched through the link.
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("empty").path))
    }

    func testReadonlyFolderIsClassifiedAndDeletableWhenAllowed() throws {
        let ro = try dir("ro")
        file("ro/.DS_Store")
        XCTAssertEqual(chmod(ro.path, 0o555), 0)
        XCTAssertTrue(FolderAttrs.read(ro).contains(.readonly))

        let matcher = TrashMatcher(patternLines: ".DS_Store", zeroLengthIsTrash: false)
        XCTAssertFalse(FolderDeleter.tryDelete(ro, matcher: matcher, deleteReadonly: false,
                                               moveToTrash: false, log: { _ in }))
        XCTAssertTrue(FolderDeleter.tryDelete(ro, matcher: matcher, deleteReadonly: true,
                                              moveToTrash: false, log: { _ in }))
        XCTAssertFalse(fm.fileExists(atPath: ro.path))
    }

    private func runScan(_ token: CancelToken) -> (FolderScanner, DispatchSemaphore) {
        let scanner = FolderScanner(matcher: TrashMatcher(patternLines: "", zeroLengthIsTrash: false)) { _, _, _ in }
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            scanner.scan(roots: [self.root], cancel: token)
            done.signal()
        }
        return (scanner, done)
    }

    func testPauseBlocksUntilResume() throws {
        try buildTree()
        let token = CancelToken()
        token.pause()
        let (scanner, done) = runScan(token)
        XCTAssertEqual(done.wait(timeout: .now() + 0.5), .timedOut, "scan should block while paused")
        XCTAssertEqual(scanner.folderCount, 0)
        token.resume()
        XCTAssertEqual(done.wait(timeout: .now() + 5), .success)
        XCTAssertGreaterThan(scanner.folderCount, 5)
    }

    func testCancelWakesPausedScan() throws {
        try buildTree()
        let token = CancelToken()
        token.pause()
        let (scanner, done) = runScan(token)
        XCTAssertEqual(done.wait(timeout: .now() + 0.3), .timedOut)
        token.cancel()
        XCTAssertEqual(done.wait(timeout: .now() + 5), .success)
        XCTAssertEqual(scanner.folderCount, 0)
    }

    func testSystemPaths() {
        XCTAssertTrue(FolderAttrs.isSystemPath("/System/Library"))
        XCTAssertTrue(FolderAttrs.isSystemPath("/usr/share"))
        XCTAssertFalse(FolderAttrs.isSystemPath("/usr/local/share"))
        XCTAssertFalse(FolderAttrs.isSystemPath("/Users/me/System"))
    }
}
