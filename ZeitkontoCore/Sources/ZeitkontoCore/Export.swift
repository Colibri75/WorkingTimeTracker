import Foundation

/// Komplettes Backup: Einstellungen und alle Einträge.
public struct Backup: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public var formatVersion: Int
    public var exportedAt: Date
    public var settings: Settings
    public var entries: [DayEntry]

    public init(exportedAt: Date, settings: Settings, entries: [DayEntry]) {
        self.formatVersion = Self.currentVersion
        self.exportedAt = exportedAt
        self.settings = settings
        self.entries = entries
    }
}

public enum BackupError: Error, Equatable, LocalizedError {
    case unsupportedVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let v):
            return "Dieses Backup stammt aus einer neueren App-Version (Format \(v)). Bitte die App aktualisieren."
        }
    }
}

public enum BackupCodec {
    public static func encode(_ backup: Backup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(backup)
    }

    public static func decode(_ data: Data) throws -> Backup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(Backup.self, from: data)
        guard backup.formatVersion <= Backup.currentVersion else {
            throw BackupError.unsupportedVersion(backup.formatVersion)
        }
        return backup
    }
}

extension Zeitkonto {
    public func backup(exportedAt: Date = Date()) -> Backup {
        Backup(exportedAt: exportedAt, settings: settings, entries: sortedEntries)
    }

    /// Übernimmt die Einstellungen aus dem Backup. Pro Tag gewinnt der zuletzt geänderte Eintrag.
    public func merged(with backup: Backup) -> Zeitkonto {
        Zeitkonto(settings: backup.settings, entries: Array(entries.values) + backup.entries, today: today)
    }

    public static let csvHeader =
        "Datum;Wochentag;Art;Gekommen;Gegangen;Anwesend;Pause;Netto;Teil-Abwesenheit;Teil-Dauer;Ist;Soll;Saldo;Konto"

    /// Tabelle für Excel (Semikolon getrennt). Enthält alle erfassten und alle fehlenden Tage bis heute.
    public func csv() -> String {
        var lines = [Self.csvHeader]
        var running = Double(settings.startBalanceMinutes)
        var day = firstRelevantDay
        while day <= today {
            running += saldo(on: day)
            let target = self.target(on: day)
            if let entry = entries[day] {
                var columns = [Format.date(day), day.weekday.shortName, entry.kind.name]
                if entry.kind == .work {
                    columns += [
                        Format.clock(entry.startMinutes),
                        Format.clock(entry.endMinutes),
                        Format.duration(Double(entry.presenceMinutes)),
                        Format.duration(Double(entry.pauseMinutes)),
                        Format.duration(Double(entry.netWorkMinutes)),
                        entry.partial?.kind.name ?? "",
                        entry.partial.map { Format.duration(Double($0.minutes)) } ?? "",
                    ]
                } else {
                    columns += Array(repeating: "", count: 7)
                }
                columns += [
                    Format.duration(credited(entry)), Format.duration(target),
                    Format.saldo(saldo(on: day)), Format.saldo(running),
                ]
                lines.append(columns.joined(separator: ";"))
            } else if isMissing(day) {
                let columns = [Format.date(day), day.weekday.shortName, "nicht erfasst"]
                    + Array(repeating: "", count: 7)
                    + [Format.duration(0), Format.duration(target), Format.saldo(saldo(on: day)), Format.saldo(running)]
                lines.append(columns.joined(separator: ";"))
            }
            day = day.adding(days: 1)
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
