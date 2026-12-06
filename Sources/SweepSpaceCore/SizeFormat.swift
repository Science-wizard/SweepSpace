import Foundation

/// Finder-style, decimal storage sizes ("1.2 GB", "812 MB", "4 KB").
public enum SizeFormat {
    private static let units: [(suffix: String, divisor: Double)] = [
        ("TB", 1_000_000_000_000),
        ("GB", 1_000_000_000),
        ("MB", 1_000_000),
        ("KB", 1_000),
    ]

    public static func string(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 KB" }
        let value = Double(bytes)
        for unit in units where value >= unit.divisor {
            let scaled = value / unit.divisor
            let digits = scaled < 10 ? 1 : 0
            return String(format: "%.\(digits)f %@", scaled, unit.suffix)
        }
        return "\(bytes) bytes"
    }

    private static let countFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        return formatter
    }()

    public static func count(_ value: Int) -> String {
        countFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    public static func percent(_ fraction: Double) -> String {
        String(format: "%.0f%%", min(max(fraction, 0), 1) * 100)
    }
}
