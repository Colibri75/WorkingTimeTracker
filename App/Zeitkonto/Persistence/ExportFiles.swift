import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// Tabelle für Excel, wird über das Teilen-Menü weitergegeben.
struct CSVExport: Transferable {
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in
            // BOM, damit Excel die Umlaute richtig erkennt.
            Data("\u{FEFF}".utf8) + Data(export.text.utf8)
        }
        .suggestedFileName("Zeitkonto.csv")
    }
}

/// Komplettes Backup als JSON, kann wieder importiert werden.
struct BackupExport: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName("Zeitkonto-Backup.json")
    }
}
