// Copyright (c) 2026 LanDen Labs - Dennis Lang
import Foundation

let appVersion: String = {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
}()
let appBuildDate = "05-Dec-2026"
let appTitle = "RED/T v\(appVersion) - Remove Empty Directories w/ Trash"
