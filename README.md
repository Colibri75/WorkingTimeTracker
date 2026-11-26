# Zeitkonto

iPhone-App zur Arbeitszeiterfassung: Kommen-Zeit, Regler für Arbeitszeit und Pause,
Überstundenkonto, Urlaubskonto und Statistik. Speicherung mit SwiftData, Sync über iCloud (CloudKit).

## Aufbau

```
zeitkonto-app/
├── ZeitkontoCore/          Rechenkern als Swift-Paket, ohne Oberfläche, mit Tests
│   ├── Sources/ZeitkontoCore/
│   │   ├── LocalDate.swift     Kalendertage ohne Zeitzonen-Probleme, ISO-Kalenderwochen
│   │   ├── Models.swift        DayEntry, PartialAbsence, Settings
│   │   ├── Zeitkonto.swift     Soll, Saldo, Konto, fehlende Tage, Woche, Urlaub, Statistik
│   │   ├── Rules.swift         Hinweise nach Arbeitszeitgesetz, Abgleich doppelter Sync-Einträge
│   │   ├── Format.swift        deutsche Schreibweisen (7:48, +0:12, 0,5 Tage)
│   │   └── Export.swift        CSV für Excel, JSON-Backup mit Import
│   └── Tests/ZeitkontoCoreTests/   42 Tests
└── App/Zeitkonto/          SwiftUI-Oberfläche
    ├── ZeitkontoApp.swift
    ├── Persistence/        SwiftData-Modell, Speichern, Einstellungen über iCloud, Export-Dateien
    └── Views/              Heute, Woche, Statistik, Einstellungen
```

Die Oberfläche rechnet nichts selbst. Alle Zahlen kommen aus `ZeitkontoCore`, deshalb
lässt sich die Rechenlogik ohne iPhone und ohne Xcode testen.

## Xcode-Projekt einrichten (einmalig, ca. 10 Minuten)

Voraussetzung: Mac mit Xcode 16 oder neuer.

1. **Neues Projekt:** Xcode → File → New → Project… → iOS → **App**.
   - Product Name: `Zeitkonto`
   - Interface: SwiftUI, Language: Swift, Storage: **None**
   - Speichern im Ordner `zeitkonto-app` (neben `App` und `ZeitkontoCore`).
2. **Vorlagen-Dateien entfernen:** Die von Xcode erzeugten Dateien `ZeitkontoApp.swift` und
   `ContentView.swift` löschen (Move to Trash).
3. **App-Code hinzufügen:** Den Inhalt von `App/Zeitkonto` (die Datei `ZeitkontoApp.swift` und
   die Ordner `Persistence` und `Views`) in die Projektnavigation ziehen.
   „Copy items if needed“ an, Target `Zeitkonto` angehakt.
4. **Rechenkern einbinden:** File → Add Package Dependencies… → **Add Local…** → Ordner
   `ZeitkontoCore` wählen → Bibliothek `ZeitkontoCore` zum Target `Zeitkonto` hinzufügen.
5. **Mindestversion:** Target → General → Minimum Deployments → **iOS 17.0**.
6. **Signing & Capabilities** (Target → Signing & Capabilities):
   - Team: deinen Developer-Account wählen.
   - **+ Capability → iCloud:** Haken bei **CloudKit** und bei **Key-value storage**.
     Unter Containers mit **+** einen Container anlegen, z. B. `iCloud.de.deinname.zeitkonto`.
   - **+ Capability → Background Modes:** Haken bei **Remote notifications**.
7. **Starten:** iPhone anschließen oder Simulator wählen und ⌘R drücken.
   Im Simulator klappt der iCloud-Sync nur, wenn du dich dort unter Einstellungen mit deiner Apple-ID anmeldest.

### Vor TestFlight oder App Store

Im [CloudKit-Dashboard](https://icloud.developer.apple.com) beim Container unter
**Schema → Deploy Schema Changes…** das Schema nach *Production* übertragen.
Für Builds direkt aus Xcode ist das nicht nötig.

## Tests ausführen

Im Terminal:

```bash
cd ZeitkontoCore
swift test
```

Oder in Xcode `ZeitkontoCore/Package.swift` öffnen und ⌘U drücken.

## Stand der Prüfung

- **Rechenkern:** alle 42 Tests laufen mit Swift 6.0.3 durch (unter Linux geprüft).
- **SwiftUI-Oberfläche:** nur auf Syntax geprüft, nicht kompiliert, weil das Apple-SDK
  nur auf dem Mac verfügbar ist. Beim ersten Build in Xcode können noch kleine
  Anpassungen nötig sein. Fehlermeldungen einfach weitergeben.

## Rechenregeln

| | |
|---|---|
| Netto-Arbeitszeit | Anwesenheit − Pause |
| Gehen | Gekommen + Anwesenheit |
| Tagessoll | Wochenstunden ÷ Arbeitstage (39 h ÷ 5 = 7:48 h) |
| Tagessaldo | Ist − Tagessoll |
| Urlaub / Krank / Feiertag | Gutschrift wie Tagessoll oder fester Wert (Standard 8:00 h) |
| Teilweise abwesend | Netto + Dauer der Abwesenheit; Teil-Urlaub zählt anteilig (4 h ÷ 8 h = 0,5 Tage) |
| Tag ohne Eintrag | −Tagessoll ab „Erfassung seit“; der heutige Tag erst ab morgen |
| Überstundenkonto | Startwert + Summe aller Tagessalden |
| Resturlaub | Übertrag aus Vorjahr + Jahresanspruch − genommen − geplant; kein Verfall |
| Doppelte Tage nach Sync | der zuletzt geänderte Eintrag gewinnt |
