// Copyright (c) 2026 LanDen Labs - Dennis Lang
import SwiftUI

/// SF Symbol based replacement for the Windows folder icon set.
struct FolderIcon: View {
    let kind: IconKind

    var body: some View {
        ZStack {
            Image(systemName: base)
                .foregroundStyle(tint)
                .font(.system(size: 13))
            if let badge = attrBadge {
                Image(systemName: badge)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.primary)
                    .offset(x: 1, y: 2)
            }
            if hasTrash {
                Image(systemName: "trash.fill")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.red)
                    .offset(x: 7, y: 5)
            }
        }
        .frame(width: 22, height: 16)
    }

    private var base: String {
        switch kind {
        case .root: return "house.fill"
        case .hidden, .hiddenTrash: return "folder"
        case .warning: return "exclamationmark.triangle.fill"
        case .protected: return "lock.shield.fill"
        case .deleted: return "checkmark.circle.fill"
        default: return "folder.fill"
        }
    }

    private var tint: Color {
        switch kind {
        case .root: return .red
        case .folder, .trash: return .yellow
        case .hidden, .hiddenTrash: return .gray
        case .locked, .lockedTrash: return .orange
        case .readonly, .readonlyTrash: return .purple
        case .warning: return .orange
        case .protected: return .blue
        case .deleted: return .green
        }
    }

    private var attrBadge: String? {
        switch kind {
        case .locked, .lockedTrash: return "lock.fill"
        case .readonly, .readonlyTrash: return "pencil.slash"
        default: return nil
        }
    }

    private var hasTrash: Bool {
        [.trash, .hiddenTrash, .lockedTrash, .readonlyTrash].contains(kind)
    }
}

extension RowColor {
    var color: Color {
        switch self {
        case .normal: return .primary
        case .willDelete: return .red
        case .untouched: return .gray
        case .protected: return .blue
        }
    }
}
