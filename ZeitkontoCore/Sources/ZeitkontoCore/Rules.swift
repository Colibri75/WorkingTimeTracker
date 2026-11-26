import Foundation

/// Hinweis, wenn ein Tag gegen das Arbeitszeitgesetz verstößt. Die App warnt nur, sie blockiert nichts.
public enum LegalHint: Hashable, Sendable {
    case pauseTooShort(requiredMinutes: Int)
    case over10Hours

    public var title: String {
        switch self {
        case .pauseTooShort: return "Pause zu kurz"
        case .over10Hours: return "Über 10 h"
        }
    }

    public var message: String {
        switch self {
        case .pauseTooShort(let required):
            let threshold = required == 45 ? 9 : 6
            return "Ab \(threshold) h Arbeitszeit sind \(required) min Pause vorgeschrieben."
        case .over10Hours:
            return "Mehr als 10 Stunden Arbeitszeit am Tag erlaubt das Arbeitszeitgesetz nicht."
        }
    }
}

/// Regeln aus § 3 und § 4 Arbeitszeitgesetz.
public enum WorkingTimeAct {
    public static func hint(netMinutes: Int, pauseMinutes: Int) -> LegalHint? {
        if netMinutes > 600 { return .over10Hours }
        if netMinutes > 540 && pauseMinutes < 45 { return .pauseTooShort(requiredMinutes: 45) }
        if netMinutes > 360 && pauseMinutes < 30 { return .pauseTooShort(requiredMinutes: 30) }
        return nil
    }
}

/// Gleicht doppelte Einträge aus dem iCloud-Sync ab: pro Tag gewinnt der zuletzt geänderte.
public enum SyncMerge {
    public static func resolve<Record>(
        _ records: [Record],
        day: (Record) -> LocalDate,
        updatedAt: (Record) -> Date
    ) -> (keep: [Record], remove: [Record]) {
        var newest: [LocalDate: Int] = [:]
        for (index, record) in records.enumerated() {
            let key = day(record)
            if let current = newest[key], updatedAt(records[current]) >= updatedAt(record) { continue }
            newest[key] = index
        }
        let keepIndices = Set(newest.values)
        var keep: [Record] = [], remove: [Record] = []
        for (index, record) in records.enumerated() {
            if keepIndices.contains(index) { keep.append(record) } else { remove.append(record) }
        }
        return (keep, remove)
    }
}
