//
//  MacroTable.swift
//  GoViet – bảng gõ tắt đã lập chỉ mục, tra theo khoá thay vì dò lần lượt.
//

struct MacroTable {
    private struct Entry {
        let order: Int
        let value: String
    }

    private var entries: [String: Entry] = [:]

    init(_ items: [(key: String, value: String)]) {
        for (order, item) in items.enumerated() where !item.key.isEmpty && entries[item.key] == nil {
            entries[item.key] = Entry(order: order, value: item.value)
        }
    }

    /// Mục đứng trước trong bảng được ưu tiên, dù khớp theo phím thô hay theo chữ đang hiển thị.
    func value(raw: String, shown: String) -> String? {
        guard let a = entries[raw] else { return entries[shown]?.value }
        guard let b = entries[shown] else { return a.value }
        return a.order <= b.order ? a.value : b.value
    }
}
