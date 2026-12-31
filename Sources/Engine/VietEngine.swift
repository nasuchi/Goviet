//
//  VietEngine.swift
//  GoViet – bộ xử lý Telex / VNI.
//
//  Nguyên tắc: lưu lại chuỗi phím thô (keys) của từ đang gõ và mỗi lần có phím
//  mới thì tính lại toàn bộ từ đầu. Cách này luôn cho kết quả nhất quán, không
//  phụ thuộc vào trạng thái của ứng dụng đích (Chrome, Spotlight, ...).
//

import Foundation

public enum TypingMethod: Int {
    case telex = 0
    case vni = 1
}

enum Mark {
    case none, hat, breve, horn, stroke   // hat: â ê ô · breve: ă · horn: ơ ư · stroke: đ
}

struct VChar {
    var base: Character          // chữ thường a-z (hoặc ký tự literal)
    var mark: Mark = .none
    var upper: Bool = false
}

struct EngineState {
    var chars: [VChar] = []
    var tone: Int = 0            // 0 không dấu, 1 sắc, 2 huyền, 3 hỏi, 4 ngã, 5 nặng
    var standaloneW: Int? = nil  // vị trí "ư" sinh ra từ phím w đứng riêng (Telex)

    var hasTransform: Bool {
        tone != 0 || chars.contains { $0.mark != .none }
    }
}

struct SyllableParts {
    var initial: Range<Int>
    var nucleus: Range<Int>
    var final: Range<Int>
    var hasRest: Bool
}

public final class VietEngine {

    public var method: TypingMethod = .telex
    /// true: hoà, thuý (kiểu mới) · false: hòa, thúy (kiểu cũ)
    public var modernTone: Bool = false
    /// Kiểm tra chính tả: chỉ bỏ dấu khi hợp lệ, tự khôi phục từ không phải tiếng Việt.
    public var checkSpelling: Bool = true
    /// Telex: phím w đứng riêng thành "ư".
    public var quickW: Bool = true

    public private(set) var keys: [Character] = []

    public init() {}

    func valid(_ st: EngineState) -> Bool { !checkSpelling || Self.isValid(st) }

    /// Chuyển cả cụm từ gõ kiểu Telex/VNI sang tiếng Việt (vd "Vieejt Nam" -> "Việt Nam").
    /// Từ đã có dấu hoặc chứa ký tự khác giữ nguyên.
    public func convertPhrase(_ text: String) -> String {
        var out = ""
        var word: [Character] = []
        func flush() {
            guard !word.isEmpty else { return }
            keys = word
            out += output
            keys.removeAll()
            word.removeAll()
        }
        for ch in text {
            if accepts(ch) || (method == .vni && ch.isASCII && ch.isNumber && !word.isEmpty) {
                word.append(ch)
            } else if !ch.isASCII && ch.isLetter {
                // từ đã có dấu -> giữ nguyên
                out += String(word); word.removeAll(); out.append(ch)
            } else {
                flush(); out.append(ch)
            }
        }
        flush()
        return out
    }

    public var isEmpty: Bool { keys.isEmpty }
    public var rawText: String { String(keys) }

    public func reset() { keys.removeAll() }

    /// Phím có được bộ gõ nhận vào từ đang soạn không.
    public func accepts(_ c: Character) -> Bool {
        guard c.isASCII else { return false }
        if c.isLetter { return true }
        if method == .vni, c.isNumber, !keys.isEmpty { return true }
        return false
    }

    public func push(_ c: Character) { keys.append(c) }

    public var output: String { render(process(keys)) }

    /// Xoá ký tự hiển thị cuối cùng (không phải phím thô cuối cùng).
    public func backspace() {
        guard !keys.isEmpty else { return }
        let current = output
        if current == rawText { keys.removeLast(); return }
        var target = current
        target.removeLast()
        if target.isEmpty { keys.removeAll(); return }
        if let enc = encode(target), render(process(enc)) == target {
            keys = enc
        } else {
            keys.removeLast()
        }
    }

    // MARK: - Bảng dữ liệu

    static let vowelSet: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    static let initials: Set<String> = [
        "", "b", "c", "ch", "d", "g", "gh", "gi", "h", "k", "kh", "l", "m", "n", "ng",
        "ngh", "nh", "p", "ph", "q", "qu", "r", "s", "t", "th", "tr", "v", "x",
    ]

    static let finals: Set<String> = ["", "c", "ch", "m", "n", "ng", "nh", "p", "t"]

    static let nuclei: Set<String> = [
        "a", "e", "i", "o", "u", "y",
        "ai", "ao", "au", "ay", "eo", "eu", "ia", "ie", "iu", "oa", "oe", "oi", "oo",
        "ua", "ue", "ui", "uo", "uu", "uy", "ye",
        "ieu", "oai", "oao", "oay", "oeo", "uay", "uoi", "uou", "uya", "uye", "uyu", "yeu",
    ]

    /// Nguyên âm có mũ/móc hợp lệ (gồm cả dạng trung gian khi đang gõ).
    static let markedNuclei: Set<String> = [
        "a", "ă", "â", "e", "ê", "i", "o", "ô", "ơ", "u", "ư", "y",
        "ai", "ao", "au", "âu", "ay", "ây", "eo", "eu", "êu", "ia", "ie", "iê", "iu",
        "oa", "oă", "oe", "oi", "ôi", "ơi", "oo", "ua", "uâ", "ue", "uê", "ui",
        "uo", "uô", "uơ", "ưo", "ươ", "ưa", "ưi", "uu", "ưu", "uy", "ye", "yê",
        "ieu", "iêu", "oai", "oao", "oay", "oeo", "uay", "uây", "uoi", "uôi", "ưoi", "ươi",
        "uou", "ưou", "ươu", "uya", "uye", "uyê", "uyu", "yeu", "yêu",
    ]

    static let toneTable: [String: [Character]] = [
        "a": ["a", "á", "à", "ả", "ã", "ạ"],
        "ă": ["ă", "ắ", "ằ", "ẳ", "ẵ", "ặ"],
        "â": ["â", "ấ", "ầ", "ẩ", "ẫ", "ậ"],
        "e": ["e", "é", "è", "ẻ", "ẽ", "ẹ"],
        "ê": ["ê", "ế", "ề", "ể", "ễ", "ệ"],
        "i": ["i", "í", "ì", "ỉ", "ĩ", "ị"],
        "o": ["o", "ó", "ò", "ỏ", "õ", "ọ"],
        "ô": ["ô", "ố", "ồ", "ổ", "ỗ", "ộ"],
        "ơ": ["ơ", "ớ", "ờ", "ở", "ỡ", "ợ"],
        "u": ["u", "ú", "ù", "ủ", "ũ", "ụ"],
        "ư": ["ư", "ứ", "ừ", "ử", "ữ", "ự"],
        "y": ["y", "ý", "ỳ", "ỷ", "ỹ", "ỵ"],
    ]

    static let markedVowel: [String: (Character, Mark)] = [
        "a": ("a", .none), "ă": ("a", .breve), "â": ("a", .hat),
        "e": ("e", .none), "ê": ("e", .hat),
        "i": ("i", .none),
        "o": ("o", .none), "ô": ("o", .hat), "ơ": ("o", .horn),
        "u": ("u", .none), "ư": ("u", .horn),
        "y": ("y", .none),
    ]

    /// ký tự có dấu -> (gốc, mũ/móc, thanh)
    static let reverseTable: [Character: (Character, Mark, Int)] = {
        var r: [Character: (Character, Mark, Int)] = [:]
        for (key, forms) in toneTable {
            let (base, mark) = markedVowel[key]!
            for (t, ch) in forms.enumerated() { r[ch] = (base, mark, t) }
        }
        return r
    }()

    static func isVowel(_ c: Character) -> Bool { vowelSet.contains(c) }

    static func markedLetter(_ c: VChar) -> Character {
        switch (c.base, c.mark) {
        case ("a", .breve): return "ă"
        case ("a", .hat): return "â"
        case ("e", .hat): return "ê"
        case ("o", .hat): return "ô"
        case ("o", .horn): return "ơ"
        case ("u", .horn): return "ư"
        case ("d", .stroke): return "đ"
        default: return c.base
        }
    }

    // MARK: - Phân tích âm tiết

    static func split(_ chars: [VChar]) -> SyllableParts {
        let n = chars.count
        var i = 0
        while i < n, !isVowel(chars[i].base) { i += 1 }
        var initEnd = i
        var j = i
        while j < n, isVowel(chars[j].base) { j += 1 }
        var nucStart = i
        if initEnd == 1, chars[0].base == "q", nucStart < j, chars[nucStart].base == "u" {
            nucStart += 1; initEnd += 1
        } else if initEnd == 1, chars[0].base == "g", j - nucStart >= 2, chars[nucStart].base == "i" {
            nucStart += 1; initEnd += 1
        }
        var k = j
        while k < n, !isVowel(chars[k].base) { k += 1 }
        return SyllableParts(initial: 0..<initEnd, nucleus: nucStart..<j, final: j..<k, hasRest: k < n)
    }

    static func isValid(_ st: EngineState) -> Bool {
        for c in st.chars where !(c.base.isASCII && c.base.isLetter) { return false }
        let p = split(st.chars)
        if p.hasRest { return false }
        let ini = String(st.chars[p.initial].map { $0.base })
        let nuc = String(st.chars[p.nucleus].map { $0.base })
        let fin = String(st.chars[p.final].map { $0.base })
        guard initials.contains(ini) else { return false }
        if nuc.isEmpty { return fin.isEmpty && st.tone == 0 }
        guard nuclei.contains(nuc), finals.contains(fin) else { return false }
        let markedNuc = String(st.chars[p.nucleus].map { markedLetter($0) })
        guard markedNuclei.contains(markedNuc) else { return false }
        if ["c", "ch", "p", "t"].contains(fin), [2, 3, 4].contains(st.tone) { return false }
        // đ chỉ đứng đầu
        for (idx, c) in st.chars.enumerated() where c.mark == .stroke && idx != 0 { return false }
        return true
    }

    // MARK: - Xử lý phím

    func process(_ keys: [Character]) -> EngineState {
        var st = EngineState()
        var rawMode = false
        var undone = Set<String>()
        for (idx, key) in keys.enumerated() {
            let lower = Character(key.lowercased())
            let up = key.isUppercase
            if rawMode {
                st.chars.append(VChar(base: lower, upper: up))
                continue
            }
            if applyTransform(&st, key: key, lower: lower, undone: &undone) { continue }
            st.chars.append(VChar(base: lower, upper: up))
            if checkSpelling && st.hasTransform && !Self.isValid(st) {
                // Không phải tiếng Việt -> trả lại đúng các phím đã gõ
                rawMode = true
                st = EngineState()
                st.chars = keys[0...idx].map { VChar(base: Character($0.lowercased()), upper: $0.isUppercase) }
            }
        }
        return st
    }

    private func applyTransform(_ st: inout EngineState, key: Character, lower: Character, undone: inout Set<String>) -> Bool {
        switch method {
        case .telex:
            switch lower {
            case "s": return applyTone(&st, 1, key, &undone)
            case "f": return applyTone(&st, 2, key, &undone)
            case "r": return applyTone(&st, 3, key, &undone)
            case "x": return applyTone(&st, 4, key, &undone)
            case "j": return applyTone(&st, 5, key, &undone)
            case "z": return removeTone(&st)
            case "a", "e", "o": return applyHat(&st, target: lower, key, &undone)
            case "w": return applyHorn(&st, mode: .telexW, key, &undone)
            case "d": return applyStroke(&st, key, &undone)
            default: return false
            }
        case .vni:
            switch lower {
            case "1": return applyTone(&st, 1, key, &undone)
            case "2": return applyTone(&st, 2, key, &undone)
            case "3": return applyTone(&st, 3, key, &undone)
            case "4": return applyTone(&st, 4, key, &undone)
            case "5": return applyTone(&st, 5, key, &undone)
            case "0": return removeTone(&st)
            case "6": return applyHat(&st, target: nil, key, &undone)
            case "7": return applyHorn(&st, mode: .horn, key, &undone)
            case "8": return applyHorn(&st, mode: .breve, key, &undone)
            case "9": return applyStroke(&st, key, &undone)
            default: return false
            }
        }
    }

    private func literal(_ key: Character) -> VChar {
        VChar(base: Character(key.lowercased()), upper: key.isUppercase)
    }

    private func applyTone(_ st: inout EngineState, _ t: Int, _ key: Character, _ undone: inout Set<String>) -> Bool {
        let p = Self.split(st.chars)
        guard !p.nucleus.isEmpty else { return false }
        if st.tone == t {
            st.tone = 0
            st.chars.append(literal(key))
            undone.insert("tone")
            return true
        }
        if undone.contains("tone") { return false }
        var c = st
        c.tone = t
        guard valid(c) else { return false }
        st = c
        return true
    }

    private func removeTone(_ st: inout EngineState) -> Bool {
        guard st.tone != 0 else { return false }
        st.tone = 0
        return true
    }

    private func applyHat(_ st: inout EngineState, target: Character?, _ key: Character, _ undone: inout Set<String>) -> Bool {
        let p = Self.split(st.chars)
        let candidates = p.nucleus.reversed().filter { i in
            let b = st.chars[i].base
            return target == nil ? (b == "a" || b == "e" || b == "o") : b == target
        }
        guard let i = candidates.first else { return false }
        if st.chars[i].mark == .hat {
            st.chars[i].mark = .none
            st.chars.append(literal(key))
            undone.insert("hat")
            return true
        }
        if undone.contains("hat") { return false }
        var c = st
        c.chars[i].mark = .hat
        if c.chars[i].base == "o", i > 0, c.chars[i - 1].base == "u", c.chars[i - 1].mark == .horn {
            c.chars[i - 1].mark = .none
        }
        guard valid(c) else { return false }
        st = c
        return true
    }

    enum HornMode { case telexW, horn, breve }

    private func applyHorn(_ st: inout EngineState, mode: HornMode, _ key: Character, _ undone: inout Set<String>) -> Bool {
        let p = Self.split(st.chars)
        let nuc = Array(p.nucleus)
        let snapshot = st.chars
        let b: (Int) -> Character = { snapshot[$0].base }

        // "ww" -> "w" khi ư đứng riêng
        if mode == .telexW, let w = st.standaloneW, w == st.chars.count - 1, st.chars[w].mark == .horn {
            st.chars.remove(at: w)
            st.standaloneW = nil
            st.chars.append(literal(key))
            undone.insert("w")
            return true
        }

        var targets: [Int] = []
        if mode != .breve {
            for (k, i) in nuc.enumerated() where k + 1 < nuc.count && b(i) == "u" && b(nuc[k + 1]) == "o" {
                targets = [i, nuc[k + 1]]
                break
            }
        }
        if targets.isEmpty {
            switch mode {
            case .telexW:
                if let k = nuc.indices.first(where: { $0 + 1 < nuc.count && b(nuc[$0]) == "o" && b(nuc[$0 + 1]) == "a" }) {
                    targets = [nuc[k + 1]]
                } else if let f = nuc.first, b(f) == "u" {
                    targets = [f]
                } else if let o = nuc.last(where: { b($0) == "o" }) {
                    targets = [o]
                } else if let a = nuc.last(where: { b($0) == "a" }) {
                    targets = [a]
                } else if let u = nuc.first(where: { b($0) == "u" }) {
                    targets = [u]
                }
            case .horn:
                if let u = nuc.first(where: { b($0) == "u" }) {
                    targets = [u]
                } else if let o = nuc.last(where: { b($0) == "o" }) {
                    targets = [o]
                }
            case .breve:
                if let a = nuc.last(where: { b($0) == "a" }) { targets = [a] }
            }
        }

        if targets.isEmpty {
            // Telex: "w" đứng riêng -> "ư"
            if mode == .telexW, quickW, nuc.isEmpty, !undone.contains("w") {
                var c = st
                c.chars.append(VChar(base: "u", mark: .horn, upper: key.isUppercase))
                c.standaloneW = c.chars.count - 1
                guard valid(c) else { return false }
                st = c
                return true
            }
            return false
        }

        let markFor: (Int) -> Mark = { snapshot[$0].base == "a" ? .breve : .horn }
        if targets.allSatisfy({ st.chars[$0].mark == markFor($0) }) {
            for i in targets { st.chars[i].mark = .none }
            st.chars.append(literal(key))
            undone.insert("w")
            return true
        }
        if undone.contains("w") { return false }
        var c = st
        for i in targets { c.chars[i].mark = markFor(i) }
        guard valid(c) else { return false }
        st = c
        return true
    }

    private func applyStroke(_ st: inout EngineState, _ key: Character, _ undone: inout Set<String>) -> Bool {
        guard let first = st.chars.first, first.base == "d" else { return false }
        if first.mark == .stroke {
            st.chars[0].mark = .none
            st.chars.append(literal(key))
            undone.insert("d")
            return true
        }
        if undone.contains("d") { return false }
        var c = st
        c.chars[0].mark = .stroke
        guard valid(c) else { return false }
        st = c
        return true
    }

    // MARK: - Hiển thị

    func tonePosition(_ st: EngineState) -> Int? {
        let p = Self.split(st.chars)
        let nuc = Array(p.nucleus)
        guard !nuc.isEmpty else { return nil }
        let marked = nuc.filter { st.chars[$0].mark == .hat || st.chars[$0].mark == .breve || st.chars[$0].mark == .horn }
        if !marked.isEmpty {
            // ươ -> dấu đặt trên ơ
            return marked.last
        }
        if nuc.count == 1 { return nuc[0] }
        if nuc.count >= 3 { return nuc[1] }
        if !p.final.isEmpty { return nuc[1] }
        let pair = String(nuc.map { st.chars[$0].base })
        if ["oa", "oe", "uy"].contains(pair) { return modernTone ? nuc[1] : nuc[0] }
        return nuc[0]
    }

    func render(_ st: EngineState) -> String {
        let toneIdx = st.tone == 0 ? nil : tonePosition(st)
        var out = ""
        for (i, c) in st.chars.enumerated() {
            var s: String
            if c.mark == .stroke {
                s = "đ"
            } else if Self.isVowel(c.base) {
                var key = String(c.base)
                switch (c.base, c.mark) {
                case ("a", .breve): key = "ă"
                case ("a", .hat): key = "â"
                case ("e", .hat): key = "ê"
                case ("o", .hat): key = "ô"
                case ("o", .horn): key = "ơ"
                case ("u", .horn): key = "ư"
                default: break
                }
                let t = (i == toneIdx) ? st.tone : 0
                s = String(Self.toneTable[key]![t])
            } else {
                s = String(c.base)
            }
            if c.upper { s = s.uppercased() }
            out += s
        }
        return out
    }

    /// Chuyển một chuỗi tiếng Việt ngược lại thành chuỗi phím (để xoá từng ký tự).
    func encode(_ text: String) -> [Character]? {
        var letters: [Character] = []
        var mods: [Character] = []
        var tone = 0
        let telex = method == .telex
        for ch in text {
            let lower = Character(ch.lowercased())
            let up = ch.isUppercase
            if lower == "đ" {
                letters.append(up ? "D" : "d")
                mods.append(telex ? "d" : "9")
            } else if let (base, mark, t) = Self.reverseTable[lower] {
                letters.append(up ? Character(base.uppercased()) : base)
                if t != 0 { tone = t }
                switch mark {
                case .hat: mods.append(telex ? base : "6")
                case .breve: mods.append(telex ? "w" : "8")
                case .horn: mods.append(telex ? "w" : "7")
                default: break
                }
            } else if lower.isASCII && lower.isLetter {
                letters.append(ch)
            } else {
                return nil
            }
        }
        var seen = Set<Character>()
        var uniq: [Character] = []
        for m in mods where (m != "w" && m != "7") || !seen.contains(m) {
            seen.insert(m)
            uniq.append(m)
        }
        var result = letters + uniq
        if tone != 0 {
            result.append(telex ? Array("sfrxj")[tone - 1] : Character(String(tone)))
        }
        return result
    }
}
