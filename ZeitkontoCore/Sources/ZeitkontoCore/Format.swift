import Foundation

/// Einheitliche deutsche Schreibweisen für Zeiten, Salden und Tage.
public enum Format {
    private static let monthNames = [
        "Januar", "Februar", "März", "April", "Mai", "Juni",
        "Juli", "August", "September", "Oktober", "November", "Dezember",
    ]

    /// 468 → "7:48", −12 → "−0:12"
    public static func duration(_ minutes: Double) -> String {
        let rounded = Int(minutes.rounded())
        let value = abs(rounded)
        return (rounded < 0 ? "−" : "") + "\(value / 60):\(pad(value % 60, 2))"
    }

    /// 12 → "+0:12", 0 → "±0:00", −468 → "−7:48"
    public static func saldo(_ minutes: Double) -> String {
        let rounded = Int(minutes.rounded())
        if rounded == 0 { return "±0:00" }
        return (rounded > 0 ? "+" : "") + duration(Double(rounded))
    }

    /// Uhrzeit aus Minuten seit Mitternacht: 1500 → "01:00"
    public static func clock(_ minutes: Int) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        return "\(pad(m / 60, 2)):\(pad(m % 60, 2))"
    }

    public static func clock(_ minutes: Double) -> String { clock(Int(minutes.rounded())) }

    /// Tage mit deutschem Komma: 0.5 → "0,5", 10 → "10"
    public static func days(_ value: Double) -> String { decimal(value) }

    /// Wochenstunden: 2310 Minuten → "38,5"
    public static func hours(_ minutes: Int) -> String { decimal(Double(minutes) / 60) }

    /// 26.11.2026
    public static func date(_ date: LocalDate) -> String { "\(pad(date.day, 2)).\(pad(date.month, 2)).\(date.year)" }

    /// 26.11.
    public static func shortDate(_ date: LocalDate) -> String { "\(pad(date.day, 2)).\(pad(date.month, 2))." }

    /// 26. November
    public static func dayAndMonth(_ date: LocalDate) -> String { "\(date.day). \(monthNames[date.month - 1])" }

    public static func monthName(_ month: Int) -> String { monthNames[month - 1] }

    private static func decimal(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(rounded)
        if text.hasPrefix("-") { text = "−" + text.dropFirst() }
        return text.replacingOccurrences(of: ".", with: ",")
    }
}
