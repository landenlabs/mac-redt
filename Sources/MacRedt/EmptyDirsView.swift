// Copyright (c) 2026 LanDen Labs - Dennis Lang
import SwiftUI

/// Flat, sortable list of the empty folders found by the last scan.
struct EmptyDirsView: View {
    @ObservedObject var model: ScanModel
    @State private var filter = ".*"
    @State private var rows: [EmptyDirRow] = []
    @State private var selection = Set<String>()
    @State private var sortOrder = [KeyPathComparator(\EmptyDirRow.path)]
    @State private var filterError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupBox("Filter") {
                HStack {
                    TextField("Regular expression", text: $filter)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onSubmit(reload)
                    Button("Apply", action: reload)
                }
                .padding(4)
            }

            Table(rows, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Path", value: \.path) { row in
                    Text(row.path)
                        .foregroundColor(row.failed ? .red : .primary)
                        .help(row.path)
                }
                .width(min: 200, ideal: 380)
                TableColumn("Dir", value: \.name)
                    .width(min: 80, ideal: 140)
                TableColumn("Mod Date", value: \.modDate) { row in
                    Text(dateText(row.modDate))
                }
                .width(min: 90, ideal: 140)
                TableColumn("Create Date", value: \.createDate) { row in
                    Text(dateText(row.createDate))
                }
                .width(min: 90, ideal: 140)
                TableColumn("Category", value: \.category)
                    .width(min: 80, ideal: 150)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                Button("Delete") { delete(ids) }
                    .disabled(ids.isEmpty || !model.isIdle)
                if ids.count == 1, let id = ids.first {
                    Button("Open") { model.openInFinder(URL(fileURLWithPath: id)) }
                }
            } primaryAction: { ids in
                if let id = ids.first { model.openInFinder(URL(fileURLWithPath: id)) }
            }
            .onChange(of: sortOrder) { order in rows.sort(using: order) }

            HStack {
                Text("Count: \((selection.isEmpty ? rows.count : selection.count).formatted())")
                    .monospacedDigit()
                Spacer()
                Button("Ignore Selected Dirs") {
                    model.ignoreFolders(ids: selection)
                    reload()
                }
                .disabled(selection.isEmpty)
                Button(model.settings.moveToTrash ? "Trash Selected Dirs" : "Delete Selected Dirs") {
                    delete(selection)
                }
                .disabled(selection.isEmpty || !model.isIdle)
            }
        }
        .padding()
        .onAppear(perform: reload)
        .onChange(of: model.emptyListVersion) { _ in reload() }
        .alert("Invalid Filter", isPresented: Binding(get: { filterError != nil }, set: { if !$0 { filterError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(filterError ?? "")
        }
    }

    private func delete(_ ids: Set<String>) {
        model.deleteFolders(ids: ids)   // List reloads when the delete finishes.
    }

    private func reload() {
        do {
            rows = try model.emptyDirRows(filter: filter)
        } catch {
            filterError = error.localizedDescription + EmptyDirsView.regexHelp
            rows = (try? model.emptyDirRows(filter: ".*")) ?? []
        }
        rows.sort(using: sortOrder)
        selection.formIntersection(rows.map(\.id))
    }

    private func dateText(_ date: Date) -> String {
        date == .distantPast ? "" : date.formatted(date: .numeric, time: .shortened)
    }

    private static let regexHelp = """

        ---
        .   Match any character except newline
        \\w  Match any alphanumeric character
        \\s  Match any whitespace character
        \\d  Match any digit
        \\b  Match the beginning or end of a word
        ^   Match the beginning of the string
        $   Match the end of the string

        *   Repeat previous any number of times
        ?   Repeat previous zero or one time
        +   Repeat previous one or more
        """
}
