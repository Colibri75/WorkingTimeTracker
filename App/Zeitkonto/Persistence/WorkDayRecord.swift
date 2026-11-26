import Foundation
import SwiftData
import ZeitkontoCore

/// Ein gespeicherter Tag in SwiftData.
///
/// Für den iCloud-Sync mit CloudKit gelten Regeln: jede Eigenschaft hat einen Standardwert
/// oder ist optional, und es gibt keine eindeutigen Felder. Doppelte Tage, die beim Sync
/// entstehen können, räumt `EntryStore.removeSyncDuplicates` auf.
@Model
final class WorkDayRecord {
    /// Datum als "JJJJ-MM-TT".
    var day: String = ""
    var kind: String = DayKind.work.rawValue
    var startMinutes: Int = 480
    var presenceMinutes: Int = 0
    var pauseMinutes: Int = 0
    var partialKind: String? = nil
    var partialMinutes: Int = 0
    var updatedAt: Date = Date.now

    init(entry: DayEntry) {
        day = entry.date.iso
        kind = entry.kind.rawValue
        startMinutes = entry.startMinutes
        presenceMinutes = entry.presenceMinutes
        pauseMinutes = entry.pauseMinutes
        partialKind = entry.partial?.kind.rawValue
        partialMinutes = entry.partial?.minutes ?? 0
        updatedAt = entry.updatedAt
    }

    func apply(_ entry: DayEntry) {
        kind = entry.kind.rawValue
        startMinutes = entry.startMinutes
        presenceMinutes = entry.presenceMinutes
        pauseMinutes = entry.pauseMinutes
        partialKind = entry.partial?.kind.rawValue
        partialMinutes = entry.partial?.minutes ?? 0
        updatedAt = entry.updatedAt
    }

    var entry: DayEntry? {
        guard let date = LocalDate(iso: day) else { return nil }
        let partial = partialKind
            .flatMap { DayKind(rawValue: $0) }
            .map { PartialAbsence(kind: $0, minutes: partialMinutes) }
        return DayEntry(
            date: date,
            kind: DayKind(rawValue: kind) ?? .work,
            startMinutes: startMinutes,
            presenceMinutes: presenceMinutes,
            pauseMinutes: pauseMinutes,
            partial: partial,
            updatedAt: updatedAt
        )
    }
}
