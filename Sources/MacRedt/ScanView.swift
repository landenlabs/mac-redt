// Copyright (c) 2026 LanDen Labs - Dennis Lang
import SwiftUI

struct ScanView: View {
    @ObservedObject var model: ScanModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Please choose a folder (separate several with ;):")
            HStack {
                TextField("Folder", text: $model.folderText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.scan() }
                    .disabled(!model.isIdle)
                Button("Browse...") { model.browseFolders() }
                    .disabled(!model.isIdle)
            }

            HSplitView {
                FolderTreeView(model: model)
                    .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                LegendView(model: model)
                    .frame(minWidth: 210, idealWidth: 230, maxWidth: 320, maxHeight: .infinity)
            }

            HStack(spacing: 10) {
                progress.frame(width: 160)
                Text(model.statusText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(model.statusText)
            }

            HStack {
                Button(model.hasScanned ? "Scan again" : "Scan folders") { model.scan() }
                    .keyboardShortcut("s", modifiers: [.command])
                    .disabled(!model.isIdle)
                Button(deleteTitle) { model.deleteAll() }
                    .keyboardShortcut("d", modifiers: [.command])
                    .disabled(!model.isIdle || model.deletableCount == 0)
                if model.state == .scanning {
                    Button {
                        model.togglePause()
                    } label: {
                        Label(model.isPaused ? "Resume" : "Pause",
                              systemImage: model.isPaused ? "play.fill" : "pause.fill")
                    }
                    .keyboardShortcut("p", modifiers: [.command])
                    .disabled(model.cancelling)
                    .help(model.isPaused ? "Continue the scan" : "Pause the scan")
                }
                Button("Cancel") { model.cancel() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.isIdle || model.cancelling)
                Button("Show Log") { model.showLog() }
                Spacer()
                Button("Exit") { NSApp.terminate(nil) }
            }
        }
        .padding()
        .dropDestination(for: URL.self) { urls, _ in
            guard model.isIdle else { return false }
            model.setFolders(urls)
            return true
        }
    }

    private var deleteTitle: String {
        let verb = model.settings.moveToTrash ? "Trash folders" : "Delete folders"
        return model.deletableCount > 0 ? "\(verb) (\(model.deletableCount.formatted()))" : verb
    }

    @ViewBuilder private var progress: some View {
        switch model.state {
        case .scanning:
            if model.isPaused {
                ProgressView(value: 0.5)    // Static bar while paused.
            } else {
                ProgressView().progressViewStyle(.linear)
            }
        case .deleting:
            ProgressView(value: Double(model.progressDone), total: Double(max(model.progressTotal, 1)))
        case .idle:
            ProgressView(value: model.hasScanned ? 1 : 0)
        }
    }
}

struct FolderTreeView: View {
    @ObservedObject var model: ScanModel

    var body: some View {
        List(model.rows, selection: $model.selectedNodeID) { row in
            TreeRowView(row: row) { model.toggleExpand(row.id) }
                .tag(row.id)
        }
        .listStyle(.bordered(alternatesRowBackgrounds: false))
        .contextMenu(forSelectionType: String.self) { ids in
            TreeMenu(model: model, id: ids.first)
        } primaryAction: { ids in
            model.openInFinder(ids.first)
        }
        .overlay {
            if model.rows.isEmpty {
                Text("Press Scan to search for empty folders.\nDrop folders here to choose them.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct TreeMenu: View {
    @ObservedObject var model: ScanModel
    let id: String?

    var body: some View {
        let idle = model.isIdle && id != nil
        Button("Open folder") { model.openInFinder(id) }
            .disabled(id == nil)
        Button("Delete folders on branch") { model.deleteBranch(id) }
            .disabled(!idle)
        Divider()
        Button("Protect folder (once)") { model.protectOnce(id) }
            .disabled(!idle)
        Button("Unprotect folder") { model.unprotect(id) }
            .disabled(!idle)
        Button("Protect folder (every time)") { model.protectAlways(id) }
            .disabled(!idle)
        Divider()
        Button("Make folder writeable") { model.makeWritable(id, recurse: false) }
            .disabled(!idle)
        Button("Make folders writeable") { model.makeWritable(id, recurse: true) }
            .disabled(!idle)
        Divider()
        Button("Expand all") { model.expandAll() }
        Button("Collapse all") { model.collapseAll() }
    }
}

private struct TreeRowView: View {
    let row: TreeRow
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 3) {
            Color.clear.frame(width: CGFloat(row.depth) * 14, height: 1)
            if row.hasChildren {
                Button(action: toggle) {
                    Image(systemName: row.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 12, height: 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            } else {
                Color.clear.frame(width: 12, height: 12)
            }
            FolderIcon(kind: row.kind)
            Text(row.name)
                .foregroundColor(row.color.color)
                .lineLimit(1)
            if let modified = row.modified {
                Spacer(minLength: 12)
                Text(modified)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .help("Last modified")
            }
        }
    }
}

struct LegendView: View {
    @ObservedObject var model: ScanModel
    @State private var selection: IconKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Icon Legend:").font(.headline).padding(.leading, 4)
            List(selection: $selection) {
                Section("Type") {
                    ForEach(IconKind.typeKinds) { kind in legendRow(kind).tag(kind) }
                }
                Section("Color Key") {
                    ForEach(IconKind.statusKinds) { kind in legendRow(kind).tag(kind) }
                    colorRow(.gray, "Will not touch")
                    colorRow(.red, "Will be deleted")
                    colorRow(.blue, "Protected")
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: false))
            .onChange(of: selection) { kind in model.expandOnly(kind) }
            .help("Select a type to expand only the branches holding it")
        }
    }

    private func legendRow(_ kind: IconKind) -> some View {
        HStack(spacing: 4) {
            FolderIcon(kind: kind)
            Text(kind.label).lineLimit(1)
            Spacer()
            Text((model.counts[kind] ?? 0).formatted())
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    private func colorRow(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 14, height: 14).frame(width: 22)
            Text(label)
        }
    }
}
