// Copyright (c) 2026 LanDen Labs - Dennis Lang
import AppKit
import SwiftUI

@main
struct RedtApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window(appTitle, id: "main") {
            MainView(model: appDelegate.model, settings: appDelegate.model.settings)
                .frame(minWidth: 640, minHeight: 520)
        }
        .defaultSize(width: 820, height: 640)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = ScanModel(settings: AppSettings())

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare binary (swift run) rather than a .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Folders dropped on the Dock icon or opened with "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        guard model.isIdle else { return }
        model.setFolders(urls)
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
    }
}

struct MainView: View {
    @ObservedObject var model: ScanModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        TabView(selection: $model.selectedTab) {
            ScanView(model: model)
                .tabItem { Label("Scan", systemImage: "magnifyingglass") }
                .tag(MainTab.scan)
            SettingsView(settings: settings, model: model)
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(MainTab.settings)
            EmptyDirsView(model: model)
                .tabItem { Label("EmptyDirs", systemImage: "folder") }
                .tag(MainTab.emptyDirs)
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(MainTab.about)
        }
        .padding(8)
        .alert("RED/T", isPresented: Binding(get: { model.alertMessage != nil },
                                             set: { if !$0 { model.alertMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}
