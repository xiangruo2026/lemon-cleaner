import Foundation

enum Format {
    private static let memoryUnit = 1_073_741_824.0
    private static let diskUnit = 1_000_000_000.0

    static func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return percentText(value)
    }

    static func percent(_ fraction: Double) -> String {
        // Do not call percent(_:) here. A Double argument selects this
        // overload again, and the panel never finishes opening.
        percentText(fraction * 100)
    }

    private static func percentText(_ value: Double) -> String {
        "\(Int(value.rounded()))%"
    }

    static func temp(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))°"
    }

    static func rpmValue(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))"
    }

    static func rpmCaption(_ value: Double?) -> String {
        guard let value else { return "风扇 —" }
        return "风扇 \(Int(value.rounded())) 转"
    }

    static func memoryPair(used: UInt64, total: UInt64) -> String {
        guard total > 0 else { return "—" }
        let usedGB = Double(used) / memoryUnit
        let totalGB = (Double(total) / memoryUnit).rounded()
        return String(format: "%.1f / %.0f GB", usedGB, totalGB)
    }

    static func memoryAmount(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / memoryUnit
        if gb >= 10 { return String(format: "%.0f GB", gb) }
        if gb >= 1 { return String(format: "%.1f GB", gb) }
        let mb = Double(bytes) / 1_048_576
        if mb >= 10 { return String(format: "%.0f MB", mb) }
        if mb >= 1 { return String(format: "%.1f MB", mb) }
        return String(format: "%.0f KB", Double(bytes) / 1024)
    }

    static func diskAvailable(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / diskUnit
        if gb >= 10 { return String(format: "可用 %.0f GB", gb) }
        if gb >= 1 { return String(format: "可用 %.1f GB", gb) }
        return String(format: "可用 %.0f MB", Double(bytes) / 1_000_000)
    }

    static func diskFreeValue(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / diskUnit
        if gb >= 10 { return String(format: "%.0f", gb) }
        return String(format: "%.1f", gb)
    }

    static func junkAmount(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / diskUnit
        if gb >= 10 { return String(format: "%.1f GB", gb) }
        if gb >= 1 {
            let hundredths = (gb * 100).rounded()
            if hundredths.truncatingRemainder(dividingBy: 10) == 0 {
                return String(format: "%.1f GB", gb)
            }
            return String(format: "%.2f GB", gb)
        }
        let mb = Double(bytes) / 1_000_000
        if mb >= 10 { return String(format: "%.0f MB", mb) }
        if mb >= 1 { return String(format: "%.1f MB", mb) }
        return String(format: "%.0f KB", Double(bytes) / 1000)
    }

    static func rateNumber(_ bytesPerSec: Double) -> String {
        let mb = max(0, bytesPerSec) / 1_000_000
        if mb >= 10 { return String(format: "%.0f", mb) }
        return String(format: "%.1f", mb)
    }

    static func ratePair(down: Double, up: Double) -> String {
        "↓ \(rateNumber(down))   ↑ \(rateNumber(up)) MB/s"
    }
}
