import Foundation
import SwiftData
import ZeitkontoCore

/// Schreibzugriffe auf die Datenbank. Gelesen wird in den Views per `@Query`.
@MainActor
enum EntryStore {
    /// Speichert einen Tag. Gibt es den Tag schon (auch mehrfach), wird er überschrieben.
    static func save(_ entry: DayEntry, in context: ModelContext) {
        var entry = entry
        entry.updatedAt = .now
        let existing = records(on: entry.date, in: context)
        if let first = existing.first {
            first.apply(entry)
            for duplicate in existing.dropFirst() { context.delete(duplicate) }
        } else {
            context.insert(WorkDayRecord(entry: entry))
        }
        try? context.save()
    }

    static func delete(on date: LocalDate, in context: ModelContext) {
        for record in records(on: date, in: context) { context.delete(record) }
        try? context.save()
    }

    /// Löscht einzeln statt per Sammel-Löschung, damit CloudKit die Löschung auf andere Geräte überträgt.
    static func deleteAll(in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<WorkDayRecord>())) ?? []
        for record in all { context.delete(record) }
        try? context.save()
    }

    /// Übernimmt Einträge aus einem Backup. Pro Tag gewinnt der zuletzt geänderte.
    static func importEntries(_ entries: [DayEntry], in context: ModelContext) {
        for entry in entries {
            let existing = records(on: entry.date, in: context)
            if let first = existing.first {
                if first.updatedAt < entry.updatedAt { first.apply(entry) }
            } else {
                context.insert(WorkDayRecord(entry: entry))
            }
        }
        try? context.save()
    }

    /// Wenn zwei Geräte denselben Tag angelegt haben, bleibt nach dem Sync nur der neueste übrig.
    static func removeSyncDuplicates(in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<WorkDayRecord>())) ?? []
        let result = SyncMerge.resolve(
            all,
            day: { LocalDate(iso: $0.day) ?? LocalDate(dayNumber: 0) },
            updatedAt: { $0.updatedAt }
        )
        guard !result.remove.isEmpty else { return }
        for record in result.remove { context.delete(record) }
        try? context.save()
    }

    private static func records(on date: LocalDate, in context: ModelContext) -> [WorkDayRecord] {
        let key = date.iso
        let descriptor = FetchDescriptor<WorkDayRecord>(
            predicate: #Predicate { $0.day == key },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }
}
