//
//  InstallerApp.swift
//  Trình cài đặt GoViet – chép bộ gõ vào ~/Library/Input Methods và kích hoạt.
//

import SwiftUI
import Carbon

let imeBundleID = "com.huuanh.inputmethod.GoViet"
let imeAppName = "GoViet.app"

@main
struct InstallerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        WindowGroup {
            InstallerView()
                .frame(width: 560, height: 600)
        }
        .windowStyle(.hiddenTitleBar)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.windows.first?.isMovableByWindowBackground = true
    }
}

// MARK: - Logic cài đặt

enum InstallError: LocalizedError {
    case missingPayload, badSignature
    var errorDescription: String? {
        switch self {
        case .missingPayload: return "Không tìm thấy GoViet.app trong gói cài đặt."
        case .badSignature: return "Gói cài đặt đã bị thay đổi (chữ ký không hợp lệ). Hãy tải lại file DMG."
        }
    }
}

enum Installer {
    static var inputMethodsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Input Methods", isDirectory: true)
    }
    static var installedURL: URL { inputMethodsDir.appendingPathComponent(imeAppName) }
    static var isInstalled: Bool { FileManager.default.fileExists(atPath: installedURL.path) }

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = nil
        p.standardError = nil
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    /// Dừng tiến trình GoViet (chỉ đúng bundle ID, không đụng tiến trình khác trùng tên).
    static func terminateIME() {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: imeBundleID)
        for a in apps { a.forceTerminate() }
        if !apps.isEmpty { Thread.sleep(forTimeInterval: 0.3) }
    }

    /// Kiểm tra chữ ký của chính trình cài đặt (chữ ký này niêm phong cả GoViet.app bên trong).
    static func verifySignature(_ url: URL) -> Bool {
        run("/usr/bin/codesign", ["--verify", "--deep", "--strict", url.path]) == 0
    }

    static func sources(includeDisabled: Bool = true) -> [TISInputSource] {
        let filter = [kTISPropertyBundleID as String: imeBundleID] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, includeDisabled)?.takeRetainedValue() as? [TISInputSource] else { return [] }
        return list
    }

    static func boolProp(_ src: TISInputSource, _ key: CFString) -> Bool {
        guard let ptr = TISGetInputSourceProperty(src, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue())
    }

    static func copyPayload() throws {
        guard let payload = Bundle.main.url(forResource: "GoViet", withExtension: "app") else { throw InstallError.missingPayload }
        guard verifySignature(Bundle.main.bundleURL), verifySignature(payload) else { throw InstallError.badSignature }
        let fm = FileManager.default
        try fm.createDirectory(at: inputMethodsDir, withIntermediateDirectories: true)
        terminateIME()
        if fm.fileExists(atPath: installedURL.path) { try fm.removeItem(at: installedURL) }
        try fm.copyItem(at: payload, to: installedURL)
        run("/usr/bin/xattr", ["-cr", installedURL.path])
        TISRegisterInputSource(installedURL as CFURL)
    }

    /// Bật GoViet. Trả về nil nếu chưa thấy nguồn nhập, true/false = đã chọn được hay chưa.
    static func enableAndSelect() -> Bool? {
        let list = sources()
        guard !list.isEmpty else { return nil }
        for s in list where !boolProp(s, kTISPropertyInputSourceIsEnabled) { TISEnableInputSource(s) }
        for s in sources() where boolProp(s, kTISPropertyInputSourceIsSelectCapable) {
            if TISSelectInputSource(s) == noErr { return true }
        }
        return false
    }

    static func uninstall() throws {
        for s in sources() { TISDisableInputSource(s) }
        terminateIME()
        if isInstalled { try FileManager.default.removeItem(at: installedURL) }
    }

    static func openKeyboardSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.keyboard?InputSources",
        ]
        for u in urls { if let url = URL(string: u), NSWorkspace.shared.open(url) { return } }
    }
}

// MARK: - Giao diện

enum Phase: Equatable {
    case idle, working(String), installed(selected: Bool), removed, failed(String)
}

@MainActor
final class InstallerModel: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var glow = false
    @Published var alreadyInstalled = Installer.isInstalled

    func install() {
        phase = .working("Đang chép bộ gõ…")
        Task {
            do {
                try Installer.copyPayload()
                phase = .working("Đang kích hoạt GoViet…")
                var ok = false
                for _ in 0..<20 {
                    if let selected = Installer.enableAndSelect() { ok = selected; break }
                    try await Task.sleep(nanoseconds: 300_000_000)
                }
                alreadyInstalled = true
                phase = .installed(selected: ok)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func uninstall() {
        phase = .working("Đang gỡ bỏ…")
        Task {
            do {
                try Installer.uninstall()
                alreadyInstalled = false
                phase = .removed
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}

struct InstallerView: View {
    @StateObject private var model = InstallerModel()
    private var glow: Bool { model.glow }

    private let accent = LinearGradient(colors: [Color(red: 0.49, green: 0.36, blue: 1.0), Color(red: 0.86, green: 0.36, blue: 0.95)],
                                        startPoint: .leading, endPoint: .trailing)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.05, blue: 0.16), Color(red: 0.13, green: 0.07, blue: 0.27)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color(red: 0.55, green: 0.3, blue: 1.0).opacity(0.35))
                .frame(width: 380, height: 380)
                .blur(radius: 90)
                .offset(x: glow ? 140 : -140, y: -180)
                .animation(.easeInOut(duration: 6).repeatForever(autoreverses: true), value: glow)

            VStack(spacing: 22) {
                Spacer().frame(height: 18)
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 104, height: 104)
                    .shadow(color: Color.purple.opacity(0.6), radius: 24)
                    .scaleEffect(glow ? 1.03 : 0.97)
                    .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: glow)

                VStack(spacing: 6) {
                    Text("GoViet")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("Bộ gõ tiếng Việt cho macOS")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Feature(icon: "keyboard", text: "Telex & VNI · tự nhận diện từ tiếng Anh")
                    Feature(icon: "checkmark.seal.fill", text: "Không lỗi dấu trên Chrome, Safari, Spotlight")
                    Feature(icon: "cpu", text: "Chạy gốc trên Apple Silicon M1 → M5")
                    Feature(icon: "lock.shield", text: "Không cần quyền Trợ năng · không thu thập dữ liệu")
                }
                .padding(18)
                .frame(maxWidth: 420, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.1)))

                statusView.frame(height: 70)

                HStack(spacing: 12) {
                    Button(action: model.install) {
                        Text(model.alreadyInstalled ? "Cài đặt lại" : "Cài đặt")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 180, height: 44)
                            .background(Capsule().fill(accent))
                            .shadow(color: Color.purple.opacity(0.5), radius: 12, y: 4)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(isWorking)
                    .id("install-button")

                    if model.alreadyInstalled {
                        Button(action: model.uninstall) {
                            Text("Gỡ bỏ")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .frame(width: 120, height: 44)
                                .background(Capsule().stroke(Color.white.opacity(0.25)))
                        }
                        .buttonStyle(PressStyle())
                        .disabled(isWorking)
                        .id("uninstall-button")
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 30)
        }
        .ignoresSafeArea()
        .onAppear { model.glow = true }
    }

    private var isWorking: Bool {
        if case .working = model.phase { return true }
        return false
    }

    @ViewBuilder private var statusView: some View {
        switch model.phase {
        case .idle:
            Text("Bộ gõ sẽ được cài vào thư mục Input Methods của bạn.")
                .font(.system(size: 13)).foregroundColor(.white.opacity(0.5))
        case .working(let msg):
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(msg).font(.system(size: 13)).foregroundColor(.white.opacity(0.8))
            }
        case .installed(let selected):
            VStack(spacing: 6) {
                Label("Đã cài đặt thành công!", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundColor(Color(red: 0.4, green: 0.9, blue: 0.6))
                Text(selected
                     ? "Chọn \"GoViet\" trên thanh menu (hoặc nhấn 🌐 / Ctrl+Space) để gõ."
                     : "Mở Cài đặt › Bàn phím › Nguồn nhập › + › Tiếng Việt › GoViet.")
                    .font(.system(size: 12)).foregroundColor(.white.opacity(0.7)).multilineTextAlignment(.center)
                Button("Mở Cài đặt Bàn phím") { Installer.openKeyboardSettings() }
                    .buttonStyle(.link).font(.system(size: 12))
            }
        case .removed:
            Label("Đã gỡ GoViet.", systemImage: "trash")
                .font(.system(size: 13)).foregroundColor(.white.opacity(0.75))
        case .failed(let err):
            Text("Lỗi: \(err)").font(.system(size: 12)).foregroundColor(Color(red: 1, green: 0.5, blue: 0.5))
                .multilineTextAlignment(.center)
        }
    }
}

struct Feature: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color(red: 0.75, green: 0.6, blue: 1.0))
                .frame(width: 22)
            Text(text).font(.system(size: 13.5)).foregroundColor(.white.opacity(0.88))
        }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
