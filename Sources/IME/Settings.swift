//
//  Settings.swift
//  GoViet – lưu trữ tuỳ chọn (UserDefaults) + định nghĩa phím tắt.
//

import Cocoa
import ServiceManagement

extension Notification.Name {
    static let goVietSettingsChanged = Notification.Name("GoVietSettingsChanged")
}

enum Charset: Int {
    case unicode = 0           // Unicode dựng sẵn (NFC)
    case unicodeCombining = 1  // Unicode tổ hợp (NFD)
}

/// Phím tắt chuyển Việt ⇄ Anh. keyCode == nil nghĩa là chỉ dùng phím bổ trợ (vd ⌃⇧).
struct Hotkey: Equatable {
    static let relevant: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    static let `default` = Hotkey(modifiers: [.control, .shift], keyCode: nil, keyLabel: "")

    var modifiers: NSEvent.ModifierFlags
    var keyCode: Int?
    var keyLabel: String

    static func == (a: Hotkey, b: Hotkey) -> Bool {
        a.modifiers.rawValue == b.modifiers.rawValue && a.keyCode == b.keyCode
    }

    var symbols: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s
    }

    var display: String { symbols + keyLabel }

    static func label(for event: NSEvent) -> String {
        let special: [UInt16: String] = [
            49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 53: "⎋", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        if let s = special[event.keyCode] { return s }
        let ch = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? "?"
        return ch.uppercased()
    }
}

struct MacroItem: Identifiable, Equatable {
    var id = UUID()
    var key: String
    var value: String
}

enum Settings {
    private static let d = UserDefaults.standard

    static func registerDefaults() {
        d.register(defaults: [
            "method": 0, "modernTone": false, "vietnameseOn": true, "charset": 0,
            "showDock": true, "showMenuBar": true, "coloredIcon": false,
            "macrosEnabled": false, "checkSpelling": true, "quickW": true,
            "hotkeyEnabled": true, "hotkeyMods": Int(Hotkey.default.modifiers.rawValue),
            "hotkeyCode": -1, "hotkeyLabel": "", "playSound": false, "showHUD": true,
            "macros": [
                ["k": "vn", "v": "Việt Nam"],
                ["k": "hcm", "v": "Hồ Chí Minh"],
                ["k": "ko", "v": "không"],
            ],
        ])
    }

    /// Báo cài đặt đã đổi. `object` là tên khoá vừa đổi; nil nghĩa là mọi khoá có thể đã đổi.
    private static func notifyChanged(_ key: String?) {
        NotificationCenter.default.post(name: .goVietSettingsChanged, object: key)
    }

    private static func set(_ value: Any, _ key: String) {
        if let old = d.object(forKey: key) as? NSObject, let new = value as? NSObject, old == new { return }
        d.set(value, forKey: key)
        if key == "macros" { cachedMacroTable = nil }
        notifyChanged(key)
    }

    static var method: TypingMethod {
        get { TypingMethod(rawValue: d.integer(forKey: "method")) ?? .telex }
        set { set(newValue.rawValue, "method") }
    }
    static var modernTone: Bool {
        get { d.bool(forKey: "modernTone") } set { set(newValue, "modernTone") }
    }
    static var vietnameseOn: Bool {
        get { d.bool(forKey: "vietnameseOn") } set { set(newValue, "vietnameseOn") }
    }
    static var charset: Charset {
        get { Charset(rawValue: d.integer(forKey: "charset")) ?? .unicode }
        set { set(newValue.rawValue, "charset") }
    }
    static var showDock: Bool {
        get { d.bool(forKey: "showDock") } set { set(newValue, "showDock") }
    }
    static var showMenuBar: Bool {
        get { d.bool(forKey: "showMenuBar") } set { set(newValue, "showMenuBar") }
    }
    static var coloredIcon: Bool {
        get { d.bool(forKey: "coloredIcon") } set { set(newValue, "coloredIcon") }
    }
    static var checkSpelling: Bool {
        get { d.bool(forKey: "checkSpelling") } set { set(newValue, "checkSpelling") }
    }
    static var quickW: Bool {
        get { d.bool(forKey: "quickW") } set { set(newValue, "quickW") }
    }
    static var macrosEnabled: Bool {
        get { d.bool(forKey: "macrosEnabled") } set { set(newValue, "macrosEnabled") }
    }
    static var macros: [MacroItem] {
        get {
            let arr = d.array(forKey: "macros") as? [[String: String]] ?? []
            return arr.map { MacroItem(key: $0["k"] ?? "", value: $0["v"] ?? "") }
        }
        set { set(newValue.map { ["k": $0.key, "v": $0.value] }, "macros") }
    }
    /// Bảng tra gõ tắt giữ trong bộ nhớ; dựng lại ở lần tra đầu tiên sau khi bảng thay đổi.
    private static var cachedMacroTable: MacroTable?
    static var macroTable: MacroTable {
        if let table = cachedMacroTable { return table }
        let table = MacroTable(macros.map { (key: $0.key, value: $0.value) })
        cachedMacroTable = table
        return table
    }
    static var hotkeyEnabled: Bool {
        get { d.bool(forKey: "hotkeyEnabled") } set { set(newValue, "hotkeyEnabled") }
    }
    static var hotkey: Hotkey {
        get {
            let code = d.integer(forKey: "hotkeyCode")
            return Hotkey(modifiers: NSEvent.ModifierFlags(rawValue: UInt(d.integer(forKey: "hotkeyMods"))),
                          keyCode: code < 0 ? nil : code,
                          keyLabel: d.string(forKey: "hotkeyLabel") ?? "")
        }
        set {
            d.set(Int(newValue.modifiers.rawValue), forKey: "hotkeyMods")
            d.set(newValue.keyCode ?? -1, forKey: "hotkeyCode")
            // Ghi nhãn trước khi báo thay đổi, để menu dựng lại đọc được nhãn mới.
            d.set(newValue.keyLabel, forKey: "hotkeyLabel")
            set(newValue.keyLabel + "#\(newValue.modifiers.rawValue)#\(newValue.keyCode ?? -1)", "hotkeySig")
        }
    }
    static var playSound: Bool {
        get { d.bool(forKey: "playSound") } set { set(newValue, "playSound") }
    }
    static var showHUD: Bool {
        get { d.bool(forKey: "showHUD") } set { set(newValue, "showHUD") }
    }

    static var launchAtLogin: Bool {
        get {
            if #available(macOS 13.0, *) { return SMAppService.mainApp.status == .enabled }
            return false
        }
        set {
            if #available(macOS 13.0, *) {
                do {
                    if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    NSLog("GoViet login item: \(error)")
                }
                notifyChanged("launchAtLogin")
            }
        }
    }

    static func resetAll() {
        for key in ["method", "modernTone", "vietnameseOn", "charset", "showDock", "showMenuBar", "coloredIcon",
                    "macrosEnabled", "checkSpelling", "quickW", "hotkeyEnabled", "hotkeyMods", "hotkeyCode",
                    "hotkeyLabel", "hotkeySig", "playSound", "showHUD", "macros"] {
            d.removeObject(forKey: key)
        }
        cachedMacroTable = nil
        notifyChanged(nil)
    }
}
