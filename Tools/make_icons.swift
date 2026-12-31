// Tạo biểu tượng: swift Tools/make_icons.swift <ảnh nguồn> <thư mục đích>
import AppKit

let args = CommandLine.arguments
let srcPath = args[1]
let outDir = URL(fileURLWithPath: args[2], isDirectory: true)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func savePNG(_ rep: NSBitmapImageRep, _ name: String) {
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: outDir.appendingPathComponent(name))
}

func makeRep(_ size: Int, _ draw: (CGRect) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    draw(CGRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// 1) App icon: cắt phần squircle tím trong ảnh gốc và bo góc lại (chuẩn lưới icon macOS)
let src = NSImage(contentsOfFile: srcPath)!
let W = src.size.width, H = src.size.height
// vùng bên trong viền bạc (toạ độ theo ảnh 1024px)
let crop = CGRect(x: 158 / 1024 * W, y: 158 / 1024 * H, width: 708 / 1024 * W, height: 708 / 1024 * H)

let iconset = outDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let sizes: [(Int, String)] = [
    (16, "icon_16x16"), (32, "icon_16x16@2x"), (32, "icon_32x32"), (64, "icon_32x32@2x"),
    (128, "icon_128x128"), (256, "icon_128x128@2x"), (256, "icon_256x256"), (512, "icon_256x256@2x"),
    (512, "icon_512x512"), (1024, "icon_512x512@2x"),
]
for (px, name) in sizes {
    let rep = makeRep(px) { r in
        let inset = r.width * 0.098            // lề chuẩn của icon macOS
        let body = r.insetBy(dx: inset, dy: inset)
        let path = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = r.width * 0.02
        shadow.shadowOffset = NSSize(width: 0, height: -r.width * 0.01)
        shadow.set()
        NSColor.black.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        path.addClip()
        src.draw(in: body, from: crop, operation: .copy, fraction: 1)
    }
    savePNG(rep, "AppIcon.iconset/\(name).png")
}

// 2) Biểu tượng thanh menu (template): ô bo góc đặc với chữ "Vi" khoét rỗng
func menuIcon(_ px: Int) -> NSBitmapImageRep {
    makeRep(px) { r in
        let box = r.insetBy(dx: r.width * 0.06, dy: r.height * 0.14)
        NSColor.black.setFill()
        NSBezierPath(roundedRect: box, xRadius: r.width * 0.16, yRadius: r.width * 0.16).fill()
        let font = NSFont.systemFont(ofSize: r.height * 0.56, weight: .heavy)
        let str = NSAttributedString(string: "Vi", attributes: [.font: font, .foregroundColor: NSColor.black])
        let sz = str.size()
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        str.draw(at: NSPoint(x: (r.width - sz.width) / 2, y: (r.height - sz.height) / 2 + r.height * 0.01))
    }
}
savePNG(menuIcon(16), "menu16.png")
savePNG(menuIcon(32), "menu32.png")
print("icons ok")
