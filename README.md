# Zeitkonto

iPhone-App zur Arbeitszeiterfassung: Kommen-Zeit, Regler für Arbeitszeit und Pause,
Überstundenkonto, Urlaubskonto und Statistik. Speicherung mit SwiftData, Sync über iCloud (CloudKit).

## Aufbau

```
WorkingTimeTracker/
├── project.yml             Xcode-Projekt für XcodeGen
├── .github/workflows/      CI/CD-Pipeline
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
    ├── Views/              Heute, Woche, Statistik, Einstellungen
    └── Assets.xcassets     App-Icon und Akzentfarbe
App/Info.plist, App/Zeitkonto.entitlements   App-Einstellungen und iCloud-Berechtigungen
```

Die Oberfläche rechnet nichts selbst. Alle Zahlen kommen aus `ZeitkontoCore`, deshalb
lässt sich die Rechenlogik ohne iPhone und ohne Xcode testen.

## Auf dem Mac starten

Das Xcode-Projekt wird mit [XcodeGen](https://github.com/yonaskolb/XcodeGen) aus `project.yml`
erzeugt und nicht eingecheckt. Capabilities (iCloud, CloudKit, Key-Value Store, Hintergrund-Push),
App-Icon und Info.plist sind schon eingerichtet.

```bash
brew install xcodegen
```

```bash
DEVELOPMENT_TEAM=DEINE_TEAM_ID xcodegen generate && open Zeitkonto.xcodeproj
```

Dann iPhone oder Simulator wählen und ⌘R drücken. Im Simulator klappt der iCloud-Sync nur,
wenn du dich dort unter Einstellungen mit deiner Apple-ID anmeldest.

Bundle-ID: `de.colibri75.zeitkonto`, iCloud-Container: `iCloud.de.colibri75.zeitkonto`.
Ändern lässt sich die Bundle-ID in `project.yml` (`PRODUCT_BUNDLE_IDENTIFIER`).

## CI/CD mit GitHub Actions

Die Pipeline steht in `.github/workflows/ci.yml`.

| Wann | Was passiert |
|---|---|
| Jeder Push, jeder Branch | Rechenkern-Tests (Linux), App für den Simulator bauen (macOS) |
| Push auf `main` oder manuell gestartet | zusätzlich: archivieren, signieren, an **TestFlight** hochladen |

Die Build-Nummer ist die laufende Nummer des Pipeline-Laufs, sie steigt also automatisch.
Die Versionsnummer (`MARKETING_VERSION`, aktuell 1.0) steht in `project.yml`.
Fehlen die Secrets, wird der TestFlight-Schritt mit einer Warnung übersprungen.

**Signieren:** Die Pipeline legt pro Lauf über die App Store Connect API ein Apple-Distribution-Zertifikat
und ein App-Store-Profil an (`.github/scripts/signing.rb`), signiert damit und löscht beides danach wieder.
Automatisches Signieren durch `xcodebuild` funktioniert mit einem API-Schlüssel nicht, sobald die App
einen iCloud-Container nutzt. Bereits hochgeladene Builds bleiben gültig, weil Apple sie für TestFlight
selbst neu signiert. Vor dem Bauen prüft `.github/scripts/check_asc_api.rb` Schlüssel, Team-ID,
Bundle-ID und Capabilities und meldet Probleme verständlich.

### Einmalige Einrichtung für TestFlight

1. **Bundle-ID registrieren** auf [developer.apple.com](https://developer.apple.com/account/resources/identifiers/list):
   - Identifiers → **+** → App IDs → App → Bundle ID (explicit) `de.colibri75.zeitkonto`.
   - Capabilities: **iCloud** (mit CloudKit) und **Push Notifications** anhaken.
   - Identifiers → **+** → iCloud Containers → `iCloud.de.colibri75.zeitkonto` anlegen und
     danach bei der App-ID unter iCloud → *Configure* zuordnen.
2. **App anlegen** in [App Store Connect](https://appstoreconnect.apple.com/apps): **+** → Neue App →
   iOS, Name (muss im App Store eindeutig sein, z. B. „Zeitkonto – Arbeitszeit“),
   Sprache Deutsch, Bundle-ID von oben, SKU beliebig (z. B. `zeitkonto`).
3. **API-Schlüssel erzeugen:** App Store Connect → Benutzer und Zugriff → Integrationen →
   App Store Connect API → Teamschlüssel → **+**. Rolle **Admin** (nötig, damit die Pipeline
   Zertifikate und Profile selbst verwalten kann). Die `.p8`-Datei herunterladen
   (geht nur einmal), Schlüssel-ID und Aussteller-ID (Issuer ID) notieren.
4. **Team-ID** nachsehen: developer.apple.com → Account → Membership details.
5. **Secrets in GitHub** anlegen: Repository → Settings → Secrets and variables → Actions →
   *New repository secret*:

   | Name | Inhalt |
   |---|---|
   | `ASC_KEY_ID` | Schlüssel-ID, z. B. `ABC123DEF4` |
   | `ASC_ISSUER_ID` | Aussteller-ID (UUID) |
   | `ASC_KEY_P8` | kompletter Inhalt der `.p8`-Datei inklusive `-----BEGIN PRIVATE KEY-----` und `-----END PRIVATE KEY-----` |
   | `APPLE_TEAM_ID` | Team-ID, z. B. `A1B2C3D4E5` |

6. **CloudKit-Schema nach Production übertragen.** TestFlight-Builds nutzen die
   Production-Umgebung von CloudKit. Dafür die App einmal aus Xcode starten und einen Tag
   erfassen (legt das Schema in Development an), dann im
   [CloudKit-Dashboard](https://icloud.developer.apple.com) beim Container
   **Deploy Schema Changes…** wählen. Ohne diesen Schritt funktioniert die App in TestFlight,
   aber der iCloud-Sync nicht. Nach Änderungen am Datenmodell muss das wiederholt werden.

Danach landet jeder Push auf `main` nach ein paar Minuten Verarbeitung bei Apple in TestFlight.
Die Exportbestimmungen sind über `ITSAppUsesNonExemptEncryption = NO` schon beantwortet.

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
