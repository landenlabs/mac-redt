// Copyright (c) 2026 LanDen Labs - Dennis Lang
import AppKit
import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Remove Empty Directories w/ Trash").font(.title2).bold()
                    Text("RED/T for macOS  v\(appVersion)  (\(appBuildDate))").foregroundStyle(.secondary)
                    Text("LanDen Labs - Dennis Lang 2026")
                    Link("https://landenlabs.com/index.html", destination: URL(string: "https://landenlabs.com/index.html")!)
                    Link("https://github.com/landenlabs/cs-redt (Windows version)",
                         destination: URL(string: "https://github.com/landenlabs/cs-redt")!)
                }
            }

            GroupBox("Hints") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("• Right click on a folder to get more options.")
                    Text("• Double click a folder to open it in Finder.")
                    Text("• Click a type in the Icon Legend to expand only those branches.")
                    Text("• Drop folders on the window or the Dock icon to choose them.")
                    Text("• To scan protected locations, give RED/T Full Disk Access in System Settings › Privacy & Security.")
                    Text("• Folders in red will be deleted, gray will not be touched, blue are protected.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Credits") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("RED/T is based on Jonas John's RED (Remove Empty Directories).")
                    Text("Copyright © 2006 - 2007 Jonas John")
                    Link("www.jonasjohn.de", destination: URL(string: "http://www.jonasjohn.de/")!)
                    Text("RED is Open Source (GPL License)")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            Spacer()
        }
        .padding(20)
    }
}
