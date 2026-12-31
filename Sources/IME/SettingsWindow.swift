//
//  SettingsWindow.swift
//  GoViet – cửa sổ "Lựa chọn": Chung · Gõ tắt · Chính tả · Phím tắt · Hệ thống.
//  (Không dùng @State vì Command Line Tools không có plugin macro của SwiftUI.)
//

import Cocoa
import SwiftUI

final class SettingsModel: ObservableObject {
    @Published var tab = 0
    @Published var vietnameseOn = Settings.vietnameseOn { didSet { save { Settings.vietnameseOn = vietnameseOn } } }
    @Published var method = Settings.method.rawValue { didSet { save { Settings.method = TypingMethod(rawValue: method) ?? .telex } } }
    @Published var charset = Settings.charset.rawValue { didSet { save { Settings.charset = Charset(rawValue: charset) ?? .unicode } } }
    @Published var showDock = Settings.showDock { didSet { save { Settings.showDock = showDock } } }
    @Published var showMenuBar = Settings.showMenuBar { didSet { save { Settings.showMenuBar = showMenuBar } } }
    @Published var coloredIcon = Settings.coloredIcon { didSet { save { Settings.coloredIcon = coloredIcon } } }
    @Published var launchAtLogin = Settings.launchAtLogin { didSet { save { Settings.launchAtLogin = launchAtLogin } } }
    @Published var modernTone = Settings.modernTone { didSet { save { Settings.modernTone = modernTone } } }
    @Published var checkSpelling = Settings.checkSpelling { didSet { save { Settings.checkSpelling = checkSpelling } } }
    @Published var quickW = Settings.quickW { didSet { save { Settings.quickW = quickW } } }
    @Published var macrosEnabled = Settings.macrosEnabled { didSet { save { Settings.macrosEnabled = macrosEnabled } } }
    @Published var macros = Settings.macros { didSet { save { scheduleMacroSave() } } }
    @Published var hotkeyEnabled = Settings.hotkeyEnabled { didSet { save { Settings.hotkeyEnabled = hotkeyEnabled } } }
    @Published var playSound = Settings.playSound { didSet { save { Settings.playSound = playSound } } }
    @Published var showHUD = Settings.showHUD { didSet { save { Settings.showHUD = showHUD } } }
    @Published var hotkeyText = Settings.hotkey.display
    @Published var recording = false
    @Published var recordHint = ""
    @Published var hover = -1

    private var reloading = false
    private var monitor: Any?
    private var maxMods: NSEvent.ModifierFlags = []
    private var observer: Any?
    private var windowObservers: [Any] = []
    private var pendingMacroSave: DispatchWorkItem?

    var loginSupported: Bool { if #available(macOS 13.0, *) { return true } else { return false } }

    init() {
        observer = NotificationCenter.default.addObserver(forName: .goVietSettingsChanged, object: nil, queue: .main) { [weak self] note in
            self?.reload(note.object as? String)
        }
        // Mục khởi động cùng máy có thể bị đổi trong Cài đặt hệ thống, nên đọc lại khi quay về cửa sổ.
        windowObservers.append(NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reload("launchAtLogin")
        })
        // Rời cửa sổ, đóng cửa sổ hoặc thoát app thì ghi ngay, không đợi hết 0,4 giây.
        for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification, NSApplication.willTerminateNotification] {
            windowObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.flushMacros()
            })
        }
    }

    private func save(_ block: () -> Void) {
        if !reloading { block() }
    }

    /// Đọc lại cài đặt đã lưu. `key` là khoá vừa đổi; nil = đọc lại tất cả (bỏ phần gõ tắt chưa ghi).
    func reload(_ key: String? = nil) {
        reloading = true
        defer { reloading = false }
        func changed(_ k: String) -> Bool { key == nil || key == k }
        if changed("vietnameseOn"), vietnameseOn != Settings.vietnameseOn { vietnameseOn = Settings.vietnameseOn }
        if changed("method"), method != Settings.method.rawValue { method = Settings.method.rawValue }
        if changed("charset"), charset != Settings.charset.rawValue { charset = Settings.charset.rawValue }
        if changed("showDock"), showDock != Settings.showDock { showDock = Settings.showDock }
        if changed("showMenuBar"), showMenuBar != Settings.showMenuBar { showMenuBar = Settings.showMenuBar }
        if changed("coloredIcon"), coloredIcon != Settings.coloredIcon { coloredIcon = Settings.coloredIcon }
        if changed("launchAtLogin"), launchAtLogin != Settings.launchAtLogin { launchAtLogin = Settings.launchAtLogin }
        if changed("modernTone"), modernTone != Settings.modernTone { modernTone = Settings.modernTone }
        if changed("checkSpelling"), checkSpelling != Settings.checkSpelling { checkSpelling = Settings.checkSpelling }
        if changed("quickW"), quickW != Settings.quickW { quickW = Settings.quickW }
        if changed("macrosEnabled"), macrosEnabled != Settings.macrosEnabled { macrosEnabled = Settings.macrosEnabled }
        if changed("macros") {
            pendingMacroSave?.cancel()
            pendingMacroSave = nil
            let m = Settings.macros
            if macros.map({ [$0.key, $0.value] }) != m.map({ [$0.key, $0.value] }) { macros = m }
        }
        if changed("hotkeyEnabled"), hotkeyEnabled != Settings.hotkeyEnabled { hotkeyEnabled = Settings.hotkeyEnabled }
        if changed("playSound"), playSound != Settings.playSound { playSound = Settings.playSound }
        if changed("showHUD"), showHUD != Settings.showHUD { showHUD = Settings.showHUD }
        if changed("hotkeySig") { hotkeyText = Settings.hotkey.display }
    }

    // MARK: Ghi bảng gõ tắt

    /// Gộp các ký tự gõ liên tiếp thành một lần ghi, sau khi ngừng gõ 0,4 giây.
    private func scheduleMacroSave() {
        pendingMacroSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushMacros() }
        pendingMacroSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// Ghi ngay phần đang chờ (nếu có).
    func flushMacros() {
        guard let work = pendingMacroSave else { return }
        work.cancel()
        pendingMacroSave = nil
        Settings.macros = macros
    }

    // MARK: Gõ tắt

    func addMacro() { macros.append(MacroItem(key: "", value: "")); flushMacros() }
    func removeMacro(_ id: UUID) { macros.removeAll { $0.id == id }; flushMacros() }

    func keyBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { self.macros.first { $0.id == id }?.key ?? "" },
                set: { v in if let i = self.macros.firstIndex(where: { $0.id == id }) { self.macros[i].key = v.lowercased() } })
    }

    func valueBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { self.macros.first { $0.id == id }?.value ?? "" },
                set: { v in if let i = self.macros.firstIndex(where: { $0.id == id }) { self.macros[i].value = v } })
    }

    /// Cho phép gõ Telex/VNI không dấu trong ô nội dung rồi nhấn Enter để chuyển.
    func convertValue(_ id: UUID) {
        guard let i = macros.firstIndex(where: { $0.id == id }) else { return }
        let e = VietEngine()
        e.method = Settings.method
        e.modernTone = Settings.modernTone
        macros[i].value = e.convertPhrase(macros[i].value)
        flushMacros()
    }

    // MARK: Ghi phím tắt

    func startRecording() {
        guard !recording else { stopRecording(); return }
        recording = true
        recordHint = "Nhấn tổ hợp phím mới… (Esc để huỷ)"
        maxMods = []
        AppDelegate.shared?.hotkeys.suspended = true
        ModifierHotkeyTracker.shared.suspended = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] e in
            self?.handleRecord(e)
            return nil
        }
    }

    private func handleRecord(_ e: NSEvent) {
        let mods = e.modifierFlags.intersection(Hotkey.relevant)
        if e.type == .flagsChanged {
            if mods.isEmpty {
                let count = [NSEvent.ModifierFlags.control, .option, .shift, .command].filter { maxMods.contains($0) }.count
                if count >= 2 {
                    finish(Hotkey(modifiers: maxMods, keyCode: nil, keyLabel: ""))
                } else if count == 1 {
                    recordHint = "Cần ít nhất 2 phím bổ trợ (vd ⌃⇧) hoặc phím bổ trợ + 1 phím."
                    maxMods = []
                }
            } else {
                maxMods.formUnion(mods)
                recordHint = Hotkey(modifiers: maxMods, keyCode: nil, keyLabel: "").symbols + " …"
            }
            return
        }
        if e.keyCode == 53 && mods.isEmpty { stopRecording(); return }
        guard !mods.isEmpty else {
            NSSound.beep()
            recordHint = "Phím tắt phải có ít nhất một phím ⌃ ⌥ ⇧ ⌘."
            return
        }
        finish(Hotkey(modifiers: mods, keyCode: Int(e.keyCode), keyLabel: Hotkey.label(for: e)))
    }

    private func finish(_ hk: Hotkey) {
        Settings.hotkey = hk
        stopRecording()
    }

    func stopRecording() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        recording = false
        recordHint = ""
        ModifierHotkeyTracker.shared.suspended = false
        AppDelegate.shared?.hotkeys.suspended = false
        hotkeyText = Settings.hotkey.display
    }

    func resetHotkey() {
        Settings.hotkey = .default
        hotkeyText = Settings.hotkey.display
    }

    func setPreset(_ hk: Hotkey) {
        Settings.hotkey = hk
        hotkeyText = hk.display
    }
}

enum SettingsWindowFactory {
    static func make(model: SettingsModel) -> NSWindow {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 500),
                           styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.title = "Lựa chọn"
        win.titlebarAppearsTransparent = true
        win.contentView = NSHostingView(rootView: SettingsRoot(model: model))
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: win, queue: .main) { [weak model] _ in
            if model?.recording == true { model?.stopRecording() }
        }
        return win
    }
}

// MARK: - Giao diện

private let tabs: [(String, String, [Color])] = [
    ("gearshape.fill", "Chung", [Color(red: 0.55, green: 0.6, blue: 0.7), Color(red: 0.35, green: 0.4, blue: 0.5)]),
    ("bolt.fill", "Gõ tắt", [Color(red: 1.0, green: 0.78, blue: 0.2), Color(red: 1.0, green: 0.5, blue: 0.1)]),
    ("textformat.abc", "Chính tả", [Color(red: 0.3, green: 0.85, blue: 0.5), Color(red: 0.1, green: 0.6, blue: 0.4)]),
    ("command", "Phím tắt", [Color(red: 0.6, green: 0.45, blue: 1.0), Color(red: 0.4, green: 0.3, blue: 0.9)]),
    ("wrench.and.screwdriver.fill", "Hệ thống", [Color(red: 1.0, green: 0.45, blue: 0.45), Color(red: 0.85, green: 0.25, blue: 0.4)]),
]

struct SettingsRoot: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<tabs.count, id: \.self) { i in
                    TabButton(index: i, model: model)
                }
            }
            .padding(.top, 34)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)
            .background(Color.primary.opacity(0.04))

            Divider()

            Group {
                switch model.tab {
                case 0: GeneralTab(model: model)
                case 1: MacroTab(model: model)
                case 2: SpellTab(model: model)
                case 3: HotkeyTab(model: model)
                default: SystemTab(model: model)
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 640, height: 500)
    }
}

struct TabButton: View {
    let index: Int
    @ObservedObject var model: SettingsModel

    var body: some View {
        let (icon, title, colors) = tabs[index]
        let selected = model.tab == index
        Button(action: { withAnimation(.easeOut(duration: 0.15)) { model.tab = index } }) {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                        .frame(width: 34, height: 34)
                        .shadow(color: colors[1].opacity(0.45), radius: selected ? 6 : 2, y: 2)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                }
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundColor(selected ? .accentColor : .primary.opacity(0.8))
            }
            .frame(width: 86, height: 64)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(Color.primary.opacity(selected ? 0.1 : (model.hover == index ? 0.05 : 0))))
            .scaleEffect(model.hover == index && !selected ? 1.04 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in model.hover = h ? index : (model.hover == index ? -1 : model.hover) }
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.top, 4)
    }
}

struct Note: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill").foregroundColor(.accentColor)
            Text(text).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.08)))
    }
}

struct GeneralTab: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Gõ tiếng Việt", isOn: $model.vietnameseOn).font(.system(size: 14, weight: .semibold))
            HStack(spacing: 30) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: "Kiểu gõ")
                    Picker("", selection: $model.method) {
                        Text("Telex").tag(0)
                        Text("VNI").tag(1)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180)
                }
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: "Bảng mã")
                    Picker("", selection: $model.charset) {
                        Text("Unicode dựng sẵn").tag(0)
                        Text("Unicode tổ hợp").tag(1)
                    }.labelsHidden().frame(width: 200)
                }
            }
            Divider().padding(.vertical, 2)
            SectionTitle(text: "Giao diện")
            Toggle("Hiện biểu tượng trên thanh Dock", isOn: $model.showDock)
            Toggle("Hiện biểu tượng trên thanh menu", isOn: $model.showMenuBar)
            Toggle("Dùng biểu tượng nhiều màu trên thanh menu", isOn: $model.coloredIcon)
                .disabled(!model.showMenuBar)
            Toggle("Tự động chạy khi đăng nhập", isOn: $model.launchAtLogin)
                .disabled(!model.loginSupported)
            Spacer()
            Note(text: "GoViet dùng InputMethodKit của Apple: không cần quyền Trợ năng hay Input Monitoring, không lỗi dấu trên Chrome, Safari, Spotlight.")
        }
    }
}

struct MacroTab: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Bật gõ tắt (gõ từ viết tắt rồi nhấn dấu cách để thay thế)", isOn: $model.macrosEnabled)
            HStack {
                Text("Viết tắt").frame(width: 120, alignment: .leading)
                Text("Thay thế bằng")
                Spacer()
            }
            .font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(model.macros) { item in
                        HStack(spacing: 10) {
                            TextField("vd: vn", text: model.keyBinding(item.id))
                                .textFieldStyle(.roundedBorder).frame(width: 110)
                            Image(systemName: "arrow.right").foregroundColor(.secondary)
                            TextField("vd: Vieejt Nam (Enter để thêm dấu)", text: model.valueBinding(item.id),
                                      onCommit: { model.convertValue(item.id) })
                                .textFieldStyle(.roundedBorder)
                            Button(action: { model.removeMacro(item.id) }) {
                                Image(systemName: "minus.circle.fill").foregroundColor(.red.opacity(0.8))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 250)
            .disabled(!model.macrosEnabled)
            .opacity(model.macrosEnabled ? 1 : 0.5)
            Button(action: model.addMacro) {
                Label("Thêm từ gõ tắt", systemImage: "plus.circle.fill")
            }
            .disabled(!model.macrosEnabled)
            Spacer()
            Note(text: "Trong ô \"Thay thế bằng\" bạn có thể gõ Telex/VNI không dấu rồi nhấn Enter – GoViet sẽ tự thêm dấu (vd: \"Vieejt Nam\" → \"Việt Nam\").")
        }
    }
}

struct SpellTab: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Kiểm tra chính tả tiếng Việt", isOn: $model.checkSpelling)
            Text("Chỉ bỏ dấu khi từ hợp lệ và tự khôi phục từ không phải tiếng Việt (class, windows, google…).")
                .font(.system(size: 12)).foregroundColor(.secondary).padding(.leading, 20).padding(.top, -8)
            Toggle("Đặt dấu kiểu mới (hoà, thuỷ thay vì hòa, thủy)", isOn: $model.modernTone)
            Toggle("Telex: gõ w thành ư (vd: tw → tư)", isOn: $model.quickW)
            Divider().padding(.vertical, 2)
            SectionTitle(text: "Mẹo")
            VStack(alignment: .leading, spacing: 6) {
                Text("• Gõ phím dấu 2 lần để huỷ:  ass → as,  aaa → aa,  ddd → dd")
                Text("• Đang gõ dở một từ, nhấn Esc để bỏ dấu từ đó.")
                Text("• Phím xoá (⌫) xoá ký tự cuối cùng đang hiển thị.")
            }.font(.system(size: 12.5)).foregroundColor(.primary.opacity(0.85))
            Spacer()
        }
    }
}

struct HotkeyTab: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("Dùng phím tắt để chuyển Tiếng Việt ⇄ Tiếng Anh", isOn: $model.hotkeyEnabled)
                .font(.system(size: 14, weight: .semibold))

            HStack(spacing: 14) {
                Text("Phím tắt:")
                Button(action: model.startRecording) {
                    Text(model.recording ? "Đang chờ phím…" : model.hotkeyText)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .frame(minWidth: 150, minHeight: 34)
                        .padding(.horizontal, 10)
                        .background(RoundedRectangle(cornerRadius: 9)
                            .fill(model.recording ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.07)))
                        .overlay(RoundedRectangle(cornerRadius: 9)
                            .stroke(model.recording ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: model.recording ? 2 : 1))
                }
                .buttonStyle(.plain)
                .id("hotkey-recorder")
                Button("Mặc định (⌃⇧)") { model.resetHotkey() }
            }
            .disabled(!model.hotkeyEnabled)

            if !model.recordHint.isEmpty {
                Text(model.recordHint).font(.system(size: 12)).foregroundColor(.accentColor)
            }

            HStack(spacing: 8) {
                Text("Gợi ý:").font(.system(size: 12)).foregroundColor(.secondary)
                ForEach(presets, id: \.1) { hk, name in
                    Button(name) { model.setPreset(hk) }.controlSize(.small)
                }
            }
            .disabled(!model.hotkeyEnabled)

            Divider()
            Toggle("Hiện thông báo nhỏ khi chuyển chế độ", isOn: $model.showHUD)
            Toggle("Phát âm thanh khi chuyển chế độ", isOn: $model.playSound)
            Spacer()
            Note(text: "Bấm vào ô phím tắt rồi nhấn tổ hợp mới. Có thể chỉ dùng phím bổ trợ (vd ⌃⇧, ⌥⌘) hoặc phím bổ trợ + 1 phím (vd ⌥Z, ⌃⇧Space). Tránh ⌃Space vì macOS đã dùng để đổi nguồn nhập.")
        }
    }

    private var presets: [(Hotkey, String)] {
        [
            (Hotkey(modifiers: [.control, .shift], keyCode: nil, keyLabel: ""), "⌃⇧"),
            (Hotkey(modifiers: [.option, .command], keyCode: nil, keyLabel: ""), "⌥⌘"),
            (Hotkey(modifiers: [.control, .option], keyCode: nil, keyLabel: ""), "⌃⌥"),
            (Hotkey(modifiers: [.option], keyCode: 6, keyLabel: "Z"), "⌥Z"),
        ]
    }
}

struct SystemTab: View {
    @ObservedObject var model: SettingsModel
    var body: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage)
                    .resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("GoViet \(version)").font(.system(size: 20, weight: .bold, design: .rounded))
                    Text("Bộ gõ tiếng Việt cho macOS · Apple Silicon").foregroundColor(.secondary)
                }
            }
            Divider()
            HStack(spacing: 10) {
                Button("Mở Cài đặt Bàn phím của macOS") {
                    for u in ["x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
                              "x-apple.systempreferences:com.apple.preference.keyboard"] {
                        if let url = URL(string: u), NSWorkspace.shared.open(url) { break }
                    }
                }
                Button("Khôi phục cài đặt gốc") {
                    Settings.resetAll()
                    model.reload()
                }
            }
            Button("Thoát GoViet") { NSApp.terminate(nil) }
            Spacer()
            Note(text: "Để gỡ bỏ GoViet, mở lại \"Cài đặt GoViet\" trong file DMG và bấm \"Gỡ bỏ\". Nếu thoát GoViet, macOS sẽ tự chạy lại khi bạn gõ phím với nguồn nhập GoViet.")
        }
    }
}
