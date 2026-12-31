//
//  main.swift
//  GoViet – khởi động IMKServer + AppDelegate (Dock, thanh menu, phím tắt).
//

import Cocoa
import InputMethodKit

Settings.registerDefaults()

let appDelegate = AppDelegate()
AppDelegate.shared = appDelegate
NSApplication.shared.delegate = appDelegate

let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String ?? "GoViet_1_Connection"
let server = IMKServer(name: connectionName, bundleIdentifier: Bundle.main.bundleIdentifier)
_ = server

NSApplication.shared.run()
