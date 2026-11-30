import Combine
import Foundation

public final class SettingsStore: ObservableObject {
    @Published public var settings: PlaybackSettings {
        didSet { save() }
    }

    @Published public var recentFiles: [URL] {
        didSet { saveRecentFiles() }
    }

    private let defaults: UserDefaults
    private static let settingsKey = "NTEInstrumentPlayer.settings.v2"
    private static let legacyDomain = "dev.enka.NTEPianoMidiPlayer"
    private static let legacyV2Key = "NTEPianoMidiPlayer.settings.v2"
    private static let legacyV1Key = "NTEPianoMidiPlayer.settings.v1"
    private static let legacyRecentFilesKey = "NTEPianoMidiPlayer.recentFiles.v1"
    private let recentFilesKey = "NTEInstrumentPlayer.recentFiles.v1"

    public var settingsPublisher: Published<PlaybackSettings>.Publisher { $settings }

    public convenience init() {
        self.init(defaults: .standard, legacyDefaults: UserDefaults(suiteName: Self.legacyDomain))
    }

    public init(defaults: UserDefaults, legacyDefaults: UserDefaults? = nil) {
        self.defaults = defaults
        self.settings = Self.loadSettings(defaults: defaults, legacyDefaults: legacyDefaults)
        let savedPaths = defaults.stringArray(forKey: recentFilesKey)
        let paths = savedPaths ?? legacyDefaults?.stringArray(forKey: Self.legacyRecentFilesKey) ?? []
        self.recentFiles = paths.map { URL(fileURLWithPath: $0) }
        if savedPaths == nil { defaults.set(paths, forKey: recentFilesKey) }
    }

    public func resetSettings() {
        settings = PlaybackSettings()
    }

    public func rememberFile(_ url: URL) {
        var next = recentFiles.filter { $0 != url }
        next.insert(url, at: 0)
        recentFiles = Array(next.prefix(12))
    }

    private func save() {
        let encoded = try? JSONEncoder().encode(settings.clamped())
        defaults.set(encoded, forKey: Self.settingsKey)
    }

    private func saveRecentFiles() {
        let paths = recentFiles.map(\.path)
        defaults.set(paths, forKey: recentFilesKey)
    }

    private static func loadSettings(defaults: UserDefaults, legacyDefaults: UserDefaults?) -> PlaybackSettings {
        if let current = decodeSettings(defaults.data(forKey: settingsKey)) {
            return current.clamped()
        }

        var migrated: PlaybackSettings
        if let v2 = decodeSettings(legacyDefaults?.data(forKey: legacyV2Key)) {
            migrated = v2
        } else if let v1 = decodeSettings(legacyDefaults?.data(forKey: legacyV1Key)) {
            migrated = v1
            if migrated.modifierInjectionMode == .hardwareStateLeft {
                migrated.modifierInjectionMode = .hybridLeft
            }
        } else {
            migrated = PlaybackSettings()
        }

        // The new app identity must obtain its own system permissions.
        migrated.onboardingCompletedVersion = 0
        migrated = migrated.clamped()
        if let encoded = try? JSONEncoder().encode(migrated) {
            defaults.set(encoded, forKey: settingsKey)
        }
        return migrated
    }

    private static func decodeSettings(_ data: Data?) -> PlaybackSettings? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(PlaybackSettings.self, from: data)
    }
}
