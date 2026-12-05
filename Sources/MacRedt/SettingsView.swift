// Copyright (c) 2026 LanDen Labs - Dennis Lang
import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var model: ScanModel
    @State private var confirmSystem = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupBox("General options") {
                HStack(alignment: .top, spacing: 30) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Folders with files that are all 0 KB count as empty", isOn: $settings.zeroLengthIsTrash)
                        Toggle("Delete Readonly", isOn: $settings.deleteReadonly)
                            .help("Clear the Locked flag and add write permission before deleting")
                        Toggle("Move folders to Trash (recoverable)", isOn: $settings.moveToTrash)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Keep system / locked folders (recommended)", isOn: keepSystemBinding)
                        Toggle("Don't scan hidden folders", isOn: $settings.ignoreHiddenFolders)
                        Toggle("Don't scan inside packages (.app, .bundle, ...)", isOn: $settings.skipPackages)
                            .help("Removing empty folders inside an app can break its code signature")
                    }
                    Spacer(minLength: 0)
                }
                .padding(6)
            }

            HStack(spacing: 12) {
                GroupBox("Ignore these files") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mark folders as empty if they only contain files that match these patterns:")
                            .fixedSize(horizontal: false, vertical: true)
                        PatternEditor(text: $settings.ignoreFiles)
                        Text("(One per line: name, *.ext wildcard, or /regex/)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(4)
                }
                GroupBox("Skip these folders") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Don't scan folders whose path contains:")
                            .fixedSize(horizontal: false, vertical: true)
                        PatternEditor(text: $settings.ignoreFolders)
                        Text("(Put each pattern on a new line, case-insensitive)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(4)
                }
            }

            GroupBox("Advanced") {
                HStack(spacing: 30) {
                    NumberField(label: "Max depth:", value: $settings.maxDepth, range: 1...1000)
                    NumberField(label: "Max folders (EmptyDirs list):", value: $settings.maxFolders, range: 1...1_000_000, step: 1000)
                    Spacer()
                    Button("Restore Defaults") { settings.restoreDefaults() }
                }
                .padding(6)
            }

            GroupBox("Log File") {
                HStack {
                    Button("Browse") { chooseLogFile() }
                    TextField("Log file", text: $settings.logFile)
                        .textFieldStyle(.roundedBorder)
                        .foregroundColor(logExists ? .primary : .red)
                    Button("Show Log") { model.showLog() }
                        .disabled(settings.logFile.isEmpty)
                }
                .padding(6)
            }
        }
        .padding()
        .disabled(!model.isIdle)
        .alert("Warning!", isPresented: $confirmSystem) {
            Button("Delete system folders", role: .destructive) { settings.keepSystemFolders = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Do you really want to delete empty system and locked folders?\nThis may harm your operating system or apps.")
        }
    }

    private var keepSystemBinding: Binding<Bool> {
        Binding(
            get: { settings.keepSystemFolders },
            set: { keep in
                if keep { settings.keepSystemFolders = true } else { confirmSystem = true }
            })
    }

    private var logExists: Bool {
        FileManager.default.fileExists(atPath: (settings.logFile as NSString).expandingTildeInPath)
    }

    private func chooseLogFile() {
        let panel = NSSavePanel()
        panel.title = "Log file"
        let path = (settings.logFile as NSString).expandingTildeInPath
        panel.directoryURL = URL(fileURLWithPath: (path as NSString).deletingLastPathComponent)
        panel.nameFieldStringValue = (path as NSString).lastPathComponent
        if panel.runModal() == .OK, let url = panel.url {
            settings.logFile = url.path
        }
    }
}

private struct PatternEditor: View {
    @Binding var text: String

    var body: some View {
        TextEditor(text: $text)
            .font(.system(.body, design: .monospaced))
            .autocorrectionDisabled()
            .frame(minHeight: 140)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.4)))
    }
}

private struct NumberField: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
            TextField("", value: clamped, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 90)
                .multilineTextAlignment(.trailing)
            Stepper("", value: clamped, in: range, step: step).labelsHidden()
        }
    }

    private var clamped: Binding<Int> {
        Binding(get: { value }, set: { value = AppSettings.clamp($0, range) })
    }
}
