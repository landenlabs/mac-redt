// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

/// macOS equivalents of the Windows folder attributes RED/T cares about.
///   hidden   - name starts with "." or has the UF_HIDDEN flag (Finder hidden)
///   system   - Finder "Locked" (uchg), SIP-protected (restricted), system-immutable,
///              or inside an OS location such as /System, /usr, /bin
///   readonly - current user cannot write to the folder
public struct FolderAttrs: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let hidden   = FolderAttrs(rawValue: 1 << 0)
    public static let system   = FolderAttrs(rawValue: 1 << 1)
    public static let readonly = FolderAttrs(rawValue: 1 << 2)

    static let systemFlags = UInt32(UF_IMMUTABLE) | UInt32(SF_IMMUTABLE) | UInt32(SF_RESTRICTED) | UInt32(SF_NOUNLINK)

    private static let systemPrefixes = [
        "/System", "/bin", "/sbin", "/usr", "/dev", "/cores",
        "/private/var/db", "/private/var/vm", "/Library/Apple",
    ]
    private static let systemExceptions = ["/usr/local"]

    public static func read(_ url: URL) -> FolderAttrs {
        let path = url.path
        var attrs: FolderAttrs = []
        if url.lastPathComponent.hasPrefix(".") { attrs.insert(.hidden) }

        var st = stat()
        if lstat(path, &st) == 0 {
            if st.st_flags & UInt32(UF_HIDDEN) != 0 { attrs.insert(.hidden) }
            if st.st_flags & systemFlags != 0 { attrs.insert(.system) }
        }
        if isSystemPath(path) { attrs.insert(.system) }
        if access(path, W_OK) != 0 { attrs.insert(.readonly) }
        return attrs
    }

    public static func isSystemPath(_ path: String) -> Bool {
        func under(_ p: String) -> Bool { path == p || path.hasPrefix(p + "/") }
        if systemExceptions.contains(where: under) { return false }
        return systemPrefixes.contains(where: under)
    }

    public var description: String {
        var parts = [String]()
        if contains(.hidden) { parts.append("Hidden") }
        if contains(.system) { parts.append("System") }
        if contains(.readonly) { parts.append("ReadOnly") }
        return parts.isEmpty ? "Normal" : parts.joined(separator: ", ")
    }
}
