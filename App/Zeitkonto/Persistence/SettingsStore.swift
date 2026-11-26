import Foundation
import Observation
import ZeitkontoCore

/// Hält die Einstellungen und gleicht sie über den iCloud Key-Value Store zwischen Geräten ab.
/// Eine lokale Kopie in UserDefaults sorgt dafür, dass die App auch ohne iCloud funktioniert.
@MainActor
@Observable
final class SettingsStore {
    private static let key = "settings.v1"

    var settings: Settings {
        didSet { persist() }
    }

    @ObservationIgnored private let cloud = NSUbiquitousKeyValueStore.default
    @ObservationIgnored private let local = UserDefaults.standard
    @ObservationIgnored private var isApplyingRemoteChange = false
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        let data = NSUbiquitousKeyValueStore.default.data(forKey: Self.key)
            ?? UserDefaults.standard.data(forKey: Self.key)
        settings = data.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
            ?? Settings(trackingStart: .today())

        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyRemoteChange() }
        }
        cloud.synchronize()
    }

    private func applyRemoteChange() {
        guard let data = cloud.data(forKey: Self.key),
              let remote = try? JSONDecoder().decode(Settings.self, from: data),
              remote != settings
        else { return }
        isApplyingRemoteChange = true
        settings = remote
        isApplyingRemoteChange = false
        local.set(data, forKey: Self.key)
    }

    private func persist() {
        guard !isApplyingRemoteChange, let data = try? JSONEncoder().encode(settings) else { return }
        local.set(data, forKey: Self.key)
        cloud.set(data, forKey: Self.key)
    }
}
