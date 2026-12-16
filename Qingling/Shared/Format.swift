import Foundation

enum Format {
    static func bytes(_ value: UInt64) -> String {
        let gb = Double(value) / 1_000_000_000
        if gb >= 100 { return trim(gb, places: 0) + " GB" }
        if gb >= 10 { return trim(gb, places: 1) + " GB" }
        if gb >= 1 { return trim(gb, places: 2) + " GB" }
        let mb = Double(value) / 1_000_000
        if mb >= 10 { return trim(mb, places: 0) + " MB" }
        if mb >= 1 { return trim(mb, places: 1) + " MB" }
        let kb = Double(value) / 1_000
        if kb >= 1 { return trim(kb, places: 0) + " KB" }
        if value == 0 { return "0 KB" }
        return "1 KB"
    }

    static func ringAvailable(_ value: UInt64) -> String {
        let gb = Double(value) / 1_000_000_000
        if gb >= 10 { return trim(gb, places: 0) + " GB" }
        if gb >= 1 { return trim(gb, places: 1) + " GB" }
        return bytes(value)
    }

    static func ringTotal(_ value: UInt64) -> String {
        let gb = Double(value) / 1_000_000_000
        if gb >= 1000 {
            let tb = gb / 1000
            if abs(tb - tb.rounded()) < 0.05 {
                return "共 \(Int(tb.rounded())) TB"
            }
            return "共 " + trim(tb, places: 1) + " TB"
        }
        return "共 " + ringAvailable(value)
    }

    static func count(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    static func relativeDay(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return day(date)
    }

    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(max(1, seconds)) 秒" }
        return "\(seconds / 60) 分 \(seconds % 60) 秒"
    }

    static func capacity(important: Int64?, fallback: Int?) -> UInt64 {
        if let important {
            return UInt64(max(Int64(0), important))
        }
        return UInt64(max(0, fallback ?? 0))
    }

    static func tilde(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path == home { return "~" }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private static func trim(_ value: Double, places: Int) -> String {
        let text = String(format: "%.\(places)f", value)
        guard text.contains(".") else { return text }
        var trimmed = text
        while trimmed.last == "0" { trimmed.removeLast() }
        if trimmed.last == "." { trimmed.removeLast() }
        return trimmed
    }
}
