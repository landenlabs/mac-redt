// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

/// Append-only log file. Thread-safe: the delete worker logs from a background thread.
final class RedtLog: @unchecked Sendable {
    private let lock = NSLock()
    private var handle: FileHandle?
    private var path = ""
    private var openFailed = false

    func setPath(_ newPath: String) {
        lock.lock(); defer { lock.unlock() }
        closeLocked()
        path = (newPath as NSString).expandingTildeInPath
        openFailed = false
    }

    func write(_ message: String) {
        let line = Date().formatted(date: .numeric, time: .standard) + " " + message + "\n"
        lock.lock(); defer { lock.unlock() }
        if handle == nil && !openFailed && !path.isEmpty {
            let fm = FileManager.default
            try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                    withIntermediateDirectories: true)
            if !fm.fileExists(atPath: path) {
                fm.createFile(atPath: path, contents: nil)
            }
            handle = FileHandle(forWritingAtPath: path)
            if let h = handle {
                h.seekToEndOfFile()
            } else {
                openFailed = true   // Don't retry on every message.
                NSLog("RED/T: cannot open log file %@", path)
            }
        }
        if let h = handle {
            h.write(Data(line.utf8))
        } else {
            NSLog("RED/T: %@", message)
        }
    }

    /// Flush so an external viewer sees everything.
    func close() {
        lock.lock(); defer { lock.unlock() }
        closeLocked()
    }

    private func closeLocked() {
        try? handle?.close()
        handle = nil
    }
}
