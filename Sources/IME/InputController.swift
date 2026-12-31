//
//  InputController.swift
//  GoViet – bộ điều khiển InputMethodKit.
//
//  Từ đang gõ được hiển thị dưới dạng "marked text" (văn bản đang soạn, có gạch
//  chân) và chỉ được ghi hẳn vào ứng dụng khi kết thúc từ. Đây là cơ chế chuẩn
//  của macOS (giống bộ gõ tiếng Nhật/Trung), nên không phải gửi phím Backspace
//  giả lập -> không bị lỗi dấu trên thanh địa chỉ Chrome, Spotlight, Safari,...
//

import Cocoa
import InputMethodKit

@objc(GoVietInputController)
final class GoVietInputController: IMKInputController {

    private let engine = VietEngine()
    private let notFound = NSRange(location: NSNotFound, length: NSNotFound)

    override func recognizedEvents(_ sender: Any!) -> Int {
        let mask: NSEvent.EventTypeMask = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        return Int(mask.rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        engine.reset()
    }

    override func deactivateServer(_ sender: Any!) {
        commit(sender)
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        commit(sender)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event else { return false }

        if event.type == .flagsChanged {
            if ModifierHotkeyTracker.shared.flagsChanged(event) {
                commit(sender)
                AppDelegate.shared?.toggleVietnamese()
            }
            return false
        }

        if event.type != .keyDown {
            commit(sender)
            return false
        }
        ModifierHotkeyTracker.shared.keyPressed()

        engine.method = Settings.method
        engine.modernTone = Settings.modernTone
        engine.checkSpelling = Settings.checkSpelling
        engine.quickW = Settings.quickW

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) || flags.contains(.control) || flags.contains(.option) {
            commit(sender)
            return false
        }

        if !Settings.vietnameseOn {
            commit(sender)
            return false
        }

        switch event.keyCode {
        case 51: // Delete
            if engine.isEmpty { return false }
            engine.backspace()
            updateMarkedText(sender)
            return true
        case 53: // Esc – trả lại đúng các phím đã gõ (bỏ dấu)
            if engine.isEmpty { return false }
            insert(engine.rawText, sender)
            engine.reset()
            return true
        default:
            break
        }

        guard let chars = event.characters, chars.count == 1, let ch = chars.first,
              engine.accepts(ch) else {
            // Kết thúc từ (dấu cách, Enter, dấu câu…) -> ghi từ, áp dụng gõ tắt
            commit(sender, allowMacro: true)
            return false
        }

        // Giới hạn độ dài từ đang soạn (âm tiết tiếng Việt ≤ 7 chữ) để tránh treo khi giữ phím quá lâu
        if engine.keys.count >= GoVietInputController.maxComposition {
            commit(sender)
        }
        engine.push(ch)
        updateMarkedText(sender)
        return true
    }

    static let maxComposition = 32

    // MARK: - Ghi văn bản

    private func client(_ sender: Any?) -> IMKTextInput? {
        (sender as? IMKTextInput) ?? (self.client() as IMKTextInput?)
    }

    private func encoded(_ s: String) -> String {
        Settings.charset == .unicodeCombining ? s.decomposedStringWithCanonicalMapping : s.precomposedStringWithCanonicalMapping
    }

    private func updateMarkedText(_ sender: Any?) {
        guard let c = client(sender) else { return }
        let text = encoded(engine.output)
        if text.isEmpty {
            engine.reset()
            c.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: notFound)
            return
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        let marked = NSAttributedString(string: text, attributes: attrs)
        c.setMarkedText(marked, selectionRange: NSRange(location: (text as NSString).length, length: 0),
                        replacementRange: notFound)
    }

    private func insert(_ text: String, _ sender: Any?) {
        guard let c = client(sender) else { return }
        c.insertText(text, replacementRange: notFound)
    }

    private func commit(_ sender: Any?, allowMacro: Bool = false) {
        guard !engine.isEmpty else { return }
        var text = engine.output
        if allowMacro, Settings.macrosEnabled {
            let raw = engine.rawText.lowercased()
            let shown = text.lowercased()
            if let m = Settings.macros.first(where: { !$0.key.isEmpty && ($0.key == raw || $0.key == shown) }) {
                text = m.value
                // Giữ kiểu viết hoa: "Vn" -> "Việt Nam", "VN" -> "VIỆT NAM"
                if engine.rawText.count > 1, engine.rawText == engine.rawText.uppercased() {
                    text = text.uppercased()
                }
            }
        }
        engine.reset()
        insert(encoded(text), sender)
    }

    // MARK: - Menu trong biểu tượng nguồn nhập

    override func menu() -> NSMenu! {
        let menu = NSMenu(title: "GoViet")
        let on = NSMenuItem(title: "Gõ tiếng Việt  (\(Settings.hotkey.display))", action: #selector(imkToggle(_:)), keyEquivalent: "")
        on.state = Settings.vietnameseOn ? .on : .off
        menu.addItem(on)
        menu.addItem(.separator())
        let telex = NSMenuItem(title: "Kiểu gõ Telex", action: #selector(imkTelex(_:)), keyEquivalent: "")
        telex.state = Settings.method == .telex ? .on : .off
        menu.addItem(telex)
        let vni = NSMenuItem(title: "Kiểu gõ VNI", action: #selector(imkVNI(_:)), keyEquivalent: "")
        vni.state = Settings.method == .vni ? .on : .off
        menu.addItem(vni)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Lựa chọn…", action: #selector(imkSettings(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Gõ tắt…", action: #selector(imkMacros(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Giới thiệu GoViet", action: #selector(imkAbout(_:)), keyEquivalent: ""))
        return menu
    }

    @objc func imkToggle(_ sender: Any?) { AppDelegate.shared?.toggleVietnamese() }
    @objc func imkTelex(_ sender: Any?) { Settings.method = .telex }
    @objc func imkVNI(_ sender: Any?) { Settings.method = .vni }
    @objc func imkSettings(_ sender: Any?) { AppDelegate.shared?.openSettings(tab: 0) }
    @objc func imkMacros(_ sender: Any?) { AppDelegate.shared?.openSettings(tab: 1) }
    @objc func imkAbout(_ sender: Any?) { AppDelegate.shared?.showAbout() }
}
