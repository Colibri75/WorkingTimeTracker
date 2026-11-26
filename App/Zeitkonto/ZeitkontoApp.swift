import SwiftUI
import SwiftData

@main
struct ZeitkontoApp: App {
    @State private var settingsStore = SettingsStore()

    /// SwiftData-Datenbank, die über CloudKit mit der privaten iCloud des Nutzers abgeglichen wird.
    /// Der Container kommt aus den iCloud-Capabilities des Projekts.
    private let container: ModelContainer = {
        let configuration = ModelConfiguration(cloudKitDatabase: .automatic)
        do {
            return try ModelContainer(for: WorkDayRecord.self, configurations: configuration)
        } catch {
            fatalError("Die Datenbank konnte nicht geöffnet werden: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settingsStore)
        }
        .modelContainer(container)
    }
}
