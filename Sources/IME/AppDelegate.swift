//
//  AppDelegate.swift
//  GoViet – biểu tượng Dock / thanh menu, menu chức năng, phím tắt chuyển Việt ⇄ Anh.
//

import Cocoa
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate?

    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var settingsModel: SettingsModel?
    let hotkeys = GlobalHotkey()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        buildMainMenu()
        applyAppearance()
        hotkeys.register()
        NotificationCenter.default.addObserver(forName: .goVietSettingsChanged, object: nil, queue: .main) { [weak self] note in
            self?.settingsChanged(note.object as? String)
        }
        if CommandLine.arguments.contains("--settings") { openSettings(tab: 0) }
    }

    // Bấm vào biểu tượng trên Dock -> mở cửa sổ Lựa chọn
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings(tab: 0)
        return true
    }

    // Chuột phải vào biểu tượng trên Dock -> menu chức năng
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        buildMenu(forDock: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: - Dock + thanh menu

    /// Chỉ cập nhật phần phụ thuộc vào khoá vừa đổi; nil = cập nhật tất cả.
    private func settingsChanged(_ key: String?) {
        switch key {
        case nil:
            applyAppearance()
            hotkeys.register()
        case "vietnameseOn":
            updateBadge()
            updateStatusIcon()
            updateStatusMenu()
        case "method", "charset":
            updateStatusMenu()
        case "coloredIcon":
            updateStatusIcon()
        case "showDock", "showMenuBar":
            applyAppearance()
        case "hotkeySig":
            updateStatusMenu()
            hotkeys.register()
        case "hotkeyEnabled":
            hotkeys.register()
        default:
            break // các khoá còn lại được đọc trực tiếp khi dùng, không ảnh hưởng giao diện
        }
    }

    func applyAppearance() {
        let wantDock = Settings.showDock
        let policy: NSApplication.ActivationPolicy = wantDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
            if wantDock, let icon = NSImage(named: "AppIcon") { NSApp.applicationIconImage = icon }
        }
        updateBadge()

        if Settings.showMenuBar {
            if statusItem == nil {
                statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            }
            updateStatusIcon()
            updateStatusMenu()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func updateBadge() {
        NSApp.dockTile.badgeLabel = Settings.showDock ? (Settings.vietnameseOn ? "VI" : "EN") : nil
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let vn = Settings.vietnameseOn
        button.image = StatusIcon.make(vietnamese: vn, colored: Settings.coloredIcon)
        button.toolTip = vn ? "GoViet – Tiếng Việt" : "GoViet – English"
    }

    private func updateStatusMenu() {
        guard let item = statusItem else { return }
        item.menu = buildMenu(forDock: false)
    }

    // MARK: - Menu (giống GoTiengViet)

    func buildMenu(forDock: Bool) -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, _ key: String = "", state: Bool? = nil, tag: Int = 0) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: forDock ? "" : key)
            item.target = self
            item.tag = tag
            if let s = state { item.state = s ? .on : .off }
            menu.addItem(item)
            return item
        }

        _ = add("Gõ tiếng Việt", #selector(menuToggle(_:)), "v", state: Settings.vietnameseOn)

        let methodItem = NSMenuItem(title: "Kiểu gõ", action: nil, keyEquivalent: "")
        let methodMenu = NSMenu()
        for (i, name) in ["Telex", "VNI"].enumerated() {
            let it = NSMenuItem(title: name, action: #selector(menuMethod(_:)), keyEquivalent: "")
            it.target = self; it.tag = i
            it.state = Settings.method.rawValue == i ? .on : .off
            methodMenu.addItem(it)
        }
        methodItem.submenu = methodMenu
        menu.addItem(methodItem)

        let csItem = NSMenuItem(title: "Bảng mã", action: nil, keyEquivalent: "")
        let csMenu = NSMenu()
        for (i, name) in ["Unicode dựng sẵn", "Unicode tổ hợp"].enumerated() {
            let it = NSMenuItem(title: name, action: #selector(menuCharset(_:)), keyEquivalent: "")
            it.target = self; it.tag = i
            it.state = Settings.charset.rawValue == i ? .on : .off
            csMenu.addItem(it)
        }
        csItem.submenu = csMenu
        menu.addItem(csItem)

        _ = add("Lựa chọn…", #selector(menuSettings(_:)), "l", tag: 0)
        _ = add("Gõ tắt…", #selector(menuSettings(_:)), "t", tag: 1)
        menu.addItem(.separator())
        _ = add("Phím tắt chuyển Việt ⇄ Anh: \(Settings.hotkey.display)", #selector(menuSettings(_:)), tag: 3)
        menu.addItem(.separator())
        _ = add("Giới thiệu", #selector(menuAbout(_:)))
        if !forDock {
            menu.addItem(.separator())
            _ = add("Thoát", #selector(menuQuit(_:)), "x")
        }
        return menu
    }

    @objc func menuToggle(_ sender: Any?) { toggleVietnamese() }
    @objc func menuMethod(_ sender: NSMenuItem) { Settings.method = TypingMethod(rawValue: sender.tag) ?? .telex }
    @objc func menuCharset(_ sender: NSMenuItem) { Settings.charset = Charset(rawValue: sender.tag) ?? .unicode }
    @objc func menuSettings(_ sender: NSMenuItem) { openSettings(tab: sender.tag) }
    @objc func menuAbout(_ sender: Any?) { showAbout() }
    @objc func menuQuit(_ sender: Any?) { NSApp.terminate(nil) }

    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Giới thiệu GoViet", action: #selector(menuAbout(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        let pref = appMenu.addItem(withTitle: "Lựa chọn…", action: #selector(menuSettings(_:)), keyEquivalent: ",")
        pref.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Đóng cửa sổ", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Thoát GoViet", action: #selector(menuQuit(_:)), keyEquivalent: "q").target = self
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Sửa")
        edit.addItem(withTitle: "Hoàn tác", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Làm lại", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cắt", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Sao chép", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Dán", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Chọn tất cả", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    // MARK: - Hành động

    func toggleVietnamese() {
        Settings.vietnameseOn.toggle()
        let vn = Settings.vietnameseOn
        if Settings.playSound { NSSound(named: vn ? "Tink" : "Pop")?.play() }
        if Settings.showHUD { SwitchHUD.shared.show(vietnamese: vn) }
    }

    func openSettings(tab: Int) {
        if settingsWindow == nil {
            let model = SettingsModel()
            let win = SettingsWindowFactory.make(model: model)
            win.isReleasedWhenClosed = false
            settingsWindow = win
            settingsModel = model
        }
        settingsModel?.flushMacros()
        settingsModel?.reload()
        settingsModel?.tab = tab
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func showAbout() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let alert = NSAlert()
        alert.messageText = "GoViet \(version)"
        alert.informativeText = """
        Bộ gõ tiếng Việt cho macOS (Telex / VNI).

        • Dùng InputMethodKit chuẩn của Apple – không lỗi dấu trên Chrome, Safari, Spotlight.
        • Phím tắt chuyển Việt ⇄ Anh: \(Settings.hotkey.display)
        • Nhấn Esc khi đang gõ để bỏ dấu từ hiện tại.
        """
        if let icon = NSImage(named: "AppIcon") { alert.icon = icon }
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

// MARK: - Biểu tượng thanh menu

enum StatusIcon {
    static func make(vietnamese vn: Bool, colored: Bool) -> NSImage {
        let text = vn ? "Vi" : "En"
        let img = NSImage(size: NSSize(width: 24, height: 16), flipped: false) { r in
            let box = r.insetBy(dx: 1.5, dy: 1)
            let path = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
            let font = NSFont.systemFont(ofSize: 10.5, weight: .heavy)
            if colored {
                (vn ? NSColor(calibratedRed: 0.85, green: 0.13, blue: 0.2, alpha: 1)
                    : NSColor(calibratedRed: 0.2, green: 0.42, blue: 0.85, alpha: 1)).setFill()
                path.fill()
                let color = vn ? NSColor(calibratedRed: 1, green: 0.86, blue: 0.2, alpha: 1) : NSColor.white
                let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
                let sz = s.size()
                s.draw(at: NSPoint(x: (r.width - sz.width) / 2, y: (r.height - sz.height) / 2))
            } else if vn {
                NSColor.black.setFill()
                path.fill()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
                let sz = s.size()
                s.draw(at: NSPoint(x: (r.width - sz.width) / 2, y: (r.height - sz.height) / 2))
            } else {
                NSColor.black.setStroke()
                path.lineWidth = 1.2
                path.stroke()
                let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
                let sz = s.size()
                s.draw(at: NSPoint(x: (r.width - sz.width) / 2, y: (r.height - sz.height) / 2))
            }
            return true
        }
        img.isTemplate = !colored
        return img
    }
}

// MARK: - Thông báo nhỏ khi chuyển chế độ

final class SwitchHUD {
    static let shared = SwitchHUD()
    private var panel: NSPanel?
    private var label: NSTextField?
    private var hideWork: DispatchWorkItem?

    func show(vietnamese vn: Bool) {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 210, height: 64),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.ignoresMouseEvents = true
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            let fx = NSVisualEffectView(frame: p.contentView!.bounds)
            fx.material = .hudWindow
            fx.state = .active
            fx.blendingMode = .behindWindow
            fx.wantsLayer = true
            fx.layer?.cornerRadius = 16
            fx.layer?.masksToBounds = true
            fx.autoresizingMask = [.width, .height]
            let l = NSTextField(labelWithString: "")
            l.font = .systemFont(ofSize: 20, weight: .semibold)
            l.alignment = .center
            l.frame = NSRect(x: 0, y: 18, width: 210, height: 28)
            fx.addSubview(l)
            p.contentView = fx
            panel = p
            label = l
        }
        label?.stringValue = vn ? "🇻🇳  Tiếng Việt" : "🇬🇧  English"
        if let screen = NSScreen.main, let p = panel {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.midX - p.frame.width / 2, y: f.minY + f.height * 0.18))
        }
        panel?.alphaValue = 1
        panel?.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                self?.panel?.animator().alphaValue = 0
            }, completionHandler: { self?.panel?.orderOut(nil) })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }
}

// MARK: - Phím tắt toàn cục (tổ hợp có phím thường, vd ⌥Z) qua Carbon – không cần quyền Trợ năng

final class GlobalHotkey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var suspended = false { didSet { register() } }

    func register() {
        unregister()
        let hk = Settings.hotkey
        guard !suspended, Settings.hotkeyEnabled, let code = hk.keyCode else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { AppDelegate.shared?.toggleVietnamese() }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        var mods: UInt32 = 0
        if hk.modifiers.contains(.command) { mods |= UInt32(cmdKey) }
        if hk.modifiers.contains(.option) { mods |= UInt32(optionKey) }
        if hk.modifiers.contains(.control) { mods |= UInt32(controlKey) }
        if hk.modifiers.contains(.shift) { mods |= UInt32(shiftKey) }
        let id = EventHotKeyID(signature: OSType(0x4756_4954), id: 1) // 'GVIT'
        RegisterEventHotKey(UInt32(code), mods, id, GetApplicationEventTarget(), 0, &ref)
    }

    func unregister() {
        if let r = ref { UnregisterEventHotKey(r); ref = nil }
    }
}

// MARK: - Phím tắt chỉ gồm phím bổ trợ (vd ⌃⇧) – bắt trong bộ gõ

final class ModifierHotkeyTracker {
    static let shared = ModifierHotkeyTracker()
    private var armed = false
    var suspended = false

    /// Trả về true nếu vừa nhả tổ hợp phím tắt (không kèm phím nào khác).
    func flagsChanged(_ event: NSEvent) -> Bool {
        let hk = Settings.hotkey
        guard !suspended, Settings.hotkeyEnabled, hk.keyCode == nil, !hk.modifiers.isEmpty else {
            armed = false
            return false
        }
        let mods = event.modifierFlags.intersection(Hotkey.relevant)
        if mods == hk.modifiers.intersection(Hotkey.relevant) {
            armed = true
            return false
        }
        if armed && mods.isSubset(of: hk.modifiers) {
            armed = false
            return true
        }
        armed = false
        return false
    }

    func keyPressed() { armed = false }
}
