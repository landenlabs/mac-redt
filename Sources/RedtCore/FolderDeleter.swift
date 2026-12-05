// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

public enum FolderDeleter {
    /// Re-check a folder, then delete its trash files and the folder itself.
    /// The final folder removal is a non-recursive rmdir(), so it fails (safely) if anything
    /// else appeared inside. With moveToTrash the folder (with its trash files) is moved to
    /// the Finder Trash instead, after the same content check.
    public static func tryDelete(_ dir: URL, matcher: TrashMatcher, deleteReadonly: Bool,
                                 moveToTrash: Bool, log: (String) -> Void) -> Bool {
        let path = dir.path
        var st = stat()
        guard lstat(path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else {
            log("Missing " + path)
            return false
        }

        let fm = FileManager.default
        do {
            let entries = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: FolderScanner.keys, options: [])
            var files = [URL]()
            for entry in entries {
                let rv = try entry.resourceValues(forKeys: FolderScanner.keySet)
                if rv.isDirectory == true || rv.isSymbolicLink == true
                    || !matcher.isTrash(name: entry.lastPathComponent, size: rv.fileSize ?? 1) {
                    log("Not empty \(path) (\(entry.lastPathComponent))")
                    return false
                }
                files.append(entry)
            }

            if deleteReadonly {
                _ = makeWritable(path)
            }

            if moveToTrash {
                try fm.trashItem(at: dir, resultingItemURL: nil)
                log("Trashed " + path)
            } else {
                for file in files {
                    if deleteReadonly { _ = clearImmutable(file.path) }
                    try fm.removeItem(at: file)
                }
                if rmdir(path) != 0 {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EPERM)
                }
                log("Deleted " + path)
            }
            return true
        } catch {
            log("Failed \(path) \(error.localizedDescription)")
            return false
        }
    }

    /// Clear the Finder "Locked" (uchg) flag and add owner write permission.
    /// - Returns: nil on success, else an error message.
    public static func makeWritable(_ path: String) -> String? {
        if let err = clearImmutable(path) { return err }
        if access(path, W_OK) != 0 {
            var st = stat()
            guard lstat(path, &st) == 0 else { return String(cString: strerror(errno)) }
            if chmod(path, st.st_mode | S_IWUSR) != 0 { return String(cString: strerror(errno)) }
        }
        return nil
    }

    @discardableResult
    static func clearImmutable(_ path: String) -> String? {
        var st = stat()
        guard lstat(path, &st) == 0 else { return String(cString: strerror(errno)) }
        let uchg = UInt32(UF_IMMUTABLE)
        if st.st_flags & uchg != 0, lchflags(path, st.st_flags & ~uchg) != 0 {
            return String(cString: strerror(errno))
        }
        return nil
    }
}
