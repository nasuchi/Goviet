// Kiểm thử bộ xử lý: swiftc Sources/Engine/VietEngine.swift Tests/EngineTests.swift -o build/tests && build/tests
import Foundation

var failed = 0
var passed = 0

func check(_ method: TypingMethod, _ input: String, _ expected: String, modern: Bool = false, line: Int = #line) {
    let e = VietEngine()
    e.method = method
    e.modernTone = modern
    // từng từ tách bởi dấu cách
    let out = input.split(separator: " ", omittingEmptySubsequences: false).map { word -> String in
        e.reset()
        for c in word { e.push(c) }
        return e.output
    }.joined(separator: " ")
    if out == expected { passed += 1 } else {
        failed += 1
        print("FAIL [\(method)] line \(line): '\(input)' -> '\(out)' (mong đợi '\(expected)')")
    }
}

func checkBackspace(_ method: TypingMethod, _ input: String, _ times: Int, _ expected: String, line: Int = #line) {
    let e = VietEngine()
    e.method = method
    for c in input { e.push(c) }
    for _ in 0..<times { e.backspace() }
    if e.output == expected { passed += 1 } else {
        failed += 1
        print("FAIL backspace line \(line): '\(input)' -\(times) -> '\(e.output)' (mong đợi '\(expected)')")
    }
}

let T = TypingMethod.telex, V = TypingMethod.vni

check(T, "Tieengs Vieetj", "Tiếng Việt")
check(T, "tieengs vieetj", "tiếng việt")
check(T, "dduwowngf", "đường")
check(T, "duongwdf", "đường")
check(T, "nguowif", "người")
check(T, "hoaf", "hòa")
check(T, "hoaf", "hoà", modern: true)
check(T, "thuyr", "thủy")
check(T, "thuyr", "thuỷ", modern: true)
check(T, "hoawcj", "hoặc")
check(T, "khuyeenx", "khuyễn")
check(T, "quas", "quá")
check(T, "quaan", "quân")
check(T, "giuwax", "giữa")
check(T, "gif", "gì")
check(T, "muwa", "mưa")
check(T, "muaw", "mưa")
check(T, "gwir", "gửi")
check(T, "ruwowuj", "rượu")
check(T, "w", "ư")
check(T, "ww", "w")
check(T, "tw", "tư")
check(T, "aa", "â")
check(T, "aaa", "aa")
check(T, "ass", "as")
check(T, "dd", "đ")
check(T, "ddd", "dd")
check(T, "xooong", "xoong")
check(T, "khoer", "khỏe")
check(T, "class", "class")
check(T, "windows", "windows")
check(T, "text", "text")
check(T, "google", "google")
check(T, "chrome", "chrome")
check(T, "facebook", "facebook")
check(T, "VIEETJ NAM", "VIỆT NAM")
check(T, "Ddaf Nawngx", "Đà Nẵng")
check(T, "toanf", "toàn")
check(T, "tanaf", "tần")
check(T, "baor", "bảo")
check(T, "khuyur", "khuỷu")
check(T, "ngoeoj", "ngoẹo")
check(T, "yeeu", "yêu")
check(T, "chuyeenj", "chuyện")
check(T, "trowif", "trời")
check(T, "ddepj", "đẹp")
check(T, "hocj", "học")
check(T, "sowr", "sở")
check(T, "uwt", "ưt")
check(T, "tooi", "tôi")
check(T, "laf", "là")
check(T, "sinh", "sinh")
check(T, "vieejt", "việt")
check(T, "vieetjz", "viêt")
check(T, "thuowr", "thưở")
check(T, "ddi", "đi")
check(T, "khoong", "không")
check(T, "cuar", "của")
check(T, "nhuwngx", "những")
check(T, "nawm", "năm")
check(T, "youtube", "youtube")
check(T, "github", "github")
check(T, "iphone", "iphone")

check(V, "Tie6ng1 Vie6t5", "Tiếng Việt")
check(V, "d9uong72", "đường")
check(V, "nguoi72", "người")
check(V, "hoa2", "hòa")
check(V, "hoa8c5", "hoặc")
check(V, "mua7", "mưa")
check(V, "a66", "a6")
check(V, "a11", "a1")
check(V, "test123", "test123")

checkBackspace(T, "vieetj", 1, "việ")
checkBackspace(T, "dduwowngf", 1, "đườn")
checkBackspace(T, "dduwowngf", 3, "đư")
checkBackspace(T, "dduwowngf", 2, "đườ")
checkBackspace(T, "windows", 2, "windo")
checkBackspace(V, "d9uong72", 2, "đườ")

do {
    let e = VietEngine()
    if e.convertPhrase("Vieejt Nam, xin chaof!") == "Việt Nam, xin chào!" { passed += 1 } else { failed += 1; print("FAIL convertPhrase:", e.convertPhrase("Vieejt Nam, xin chaof!")) }
    e.checkSpelling = false
    e.reset(); for c in "clas" { e.push(c) }
    if e.output == "clá" { passed += 1 } else { failed += 1; print("FAIL nospell:", e.output) }
    e.checkSpelling = true; e.quickW = false
    e.reset(); for c in "w" { e.push(c) }
    if e.output == "w" { passed += 1 } else { failed += 1; print("FAIL quickW:", e.output) }
}

// Gõ tắt: bảng tra phải cho cùng kết quả với cách dò lần lượt (mục trùng, khoá rỗng, khớp phím thô/chữ hiển thị)
do {
    typealias Item = (key: String, value: String)
    func linear(_ items: [Item], _ raw: String, _ shown: String) -> String? {
        items.first { !$0.key.isEmpty && ($0.key == raw || $0.key == shown) }?.value
    }
    let keys = ["", "vn", "as", "á", "a\u{301}", "ko"]
    var tables: [[Item]] = [[]]
    for length in 1...4 {
        for n in 0..<Int(pow(Double(keys.count), Double(length))) {
            var rest = n
            tables.append((0..<length).map { i in
                defer { rest /= keys.count }
                return (key: keys[rest % keys.count], value: "v\(i)")
            })
        }
    }
    var mismatches = 0
    for items in tables {
        let table = MacroTable(items)
        for raw in keys { for shown in keys where table.value(raw: raw, shown: shown) != linear(items, raw, shown) { mismatches += 1 } }
    }
    if mismatches == 0 { passed += 1 } else { failed += 1; print("FAIL macro table:", mismatches) }
}

print("Passed: \(passed), Failed: \(failed)")
exit(failed == 0 ? 0 : 1)
