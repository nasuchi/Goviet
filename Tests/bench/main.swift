// Đo thời gian xử lý mỗi phím gõ (không sửa gì trong app, không ghi cài đặt).
// Chạy trên máy Mac, từ thư mục GoViet:
//   swiftc -O -swift-version 5 Sources/Engine/VietEngine.swift Tests/bench/main.swift -o /tmp/goviet-bench && /tmp/goviet-bench
import Foundation

var sink = 0   // giữ kết quả để trình biên dịch không bỏ phần đang đo

/// Trả về (trung vị, p95) micro giây cho MỘT lần gọi, qua nhiều lượt đo.
func measure(samples: Int = 200, inner: Int, calls: Int, _ body: () -> Void) -> (Double, Double) {
    for _ in 0..<(inner * 5) { body() }   // làm nóng
    var r: [Double] = []
    for _ in 0..<samples {
        let t0 = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<inner { body() }
        let t1 = DispatchTime.now().uptimeNanoseconds
        r.append(Double(t1 - t0) / Double(inner * calls) / 1000)
    }
    r.sort()
    return (r[samples / 2], r[samples * 95 / 100])
}

func row(_ name: String, _ v: (Double, Double)) {
    print(name.padding(toLength: 50, withPad: " ", startingAt: 0)
        + String(format: "%9.2f %9.2f   %8.4f%%", v.0, v.1, v.0 / 16_667 * 100))
}

/// Gõ cả danh sách từ; sau mỗi phím lấy output + chuẩn hoá NFC như InputController.
func typeWords(_ e: VietEngine, _ words: [[Character]]) {
    for w in words {
        e.reset()
        for c in w { e.push(c); sink &+= e.output.precomposedStringWithCanonicalMapping.utf8.count }
    }
}

let telex = "Tieengs Vieetj laf ngoon nguwx cuar nguowif Vieetj truwowngf ddaij hocj nghieeng khuyeens khoong nhuwngx dduwowngf chuyeenj windows google facebook chrome"
    .split(separator: " ").map { Array($0) }
let vni = "Tie6ng1 Vie6t5 la2 ngo6n ngu74 cu3a ngu7o7i2 d9uong72 hoa8c5 nghie6ng khuye6n1 kho6ng test123"
    .split(separator: " ").map { Array($0) }

print("micro giây cho mỗi phím".padding(toLength: 50, withPad: " ", startingAt: 0) + " trung vị      p95   % khung 60Hz")
let e = VietEngine()
row("Telex, văn bản thường", measure(inner: 5, calls: telex.reduce(0) { $0 + $1.count }) { typeWords(e, telex) })
e.method = .vni
row("VNI, văn bản thường", measure(inner: 5, calls: vni.reduce(0) { $0 + $1.count }) { typeWords(e, vni) })
e.method = .telex

func single(_ name: String, _ keys: String, spelling: Bool = true) {
    e.checkSpelling = spelling
    e.reset(); for c in keys { e.push(c) }
    row(name, measure(inner: 20, calls: 1) { sink &+= e.output.precomposedStringWithCanonicalMapping.utf8.count })
    e.checkSpelling = true
}
print("\nMột phím khi từ đã dài n phím (tính lại từ đầu)")
for n in [1, 3, 5, 7, 9] { single("  nghieengs… n=\(n)", String("nghieengs".prefix(n))) }
single("  32 phím phụ âm (giữ phím)", String(repeating: "h", count: 32))
single("  32 phím 'a' (giữ phím)", String(repeating: "a", count: 32))
single("  32 phím 'as' xen kẽ, tắt chính tả", String(repeating: "as", count: 16), spelling: false)
single("  32 phím 'w', tắt chính tả", String(repeating: "w", count: 32), spelling: false)

print("\nXoá (backspace) một ký tự")
let bk = Array("nghieengs")
row("  nghieengs", measure(inner: 20, calls: 1) {
    e.reset(); for c in bk { e.push(c) }
    e.backspace(); sink &+= e.output.utf8.count
})

print("\nĐọc cài đặt")
let d = UserDefaults.standard
d.register(defaults: ["method": 0, "modernTone": false, "vietnameseOn": true,   // chỉ trong bộ nhớ, không ghi đĩa
                      "charset": 0, "checkSpelling": true, "quickW": true])
row("  6 lần đọc UserDefaults", measure(inner: 50, calls: 1) {
    sink &+= d.integer(forKey: "method") &+ d.integer(forKey: "charset")
    for k in ["modernTone", "checkSpelling", "quickW", "vietnameseOn"] where d.bool(forKey: k) { sink &+= 1 }
})
#if !os(macOS)
print("  (Foundation trên Linux khác macOS: dòng UserDefaults không đại diện cho máy Mac)")
#endif
if sink == 42 { print(sink) }
