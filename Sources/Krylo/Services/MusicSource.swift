import AppKit

/// The places music usually comes from. On the Music tab the lit one is where
/// it comes from now; pressing another opens it.
enum MusicSource: String, CaseIterable, Identifiable {
    case spotify, music, browser

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spotify: "Spotify"
        case .music: "Apple Music"
        case .browser: localized("Browser")
        }
    }

    /// As picked in Settings. Until then: Spotify where it is installed, and
    /// Apple Music, which every Mac has, only where it is not.
    @MainActor
    static var shown: [MusicSource] {
        if let picked = ConfigStore.shared.musicSources {
            return allCases.filter { picked.contains($0.rawValue) }
        }
        return PlayerApp.spotify.isInstalled ? [.spotify, .browser] : [.music, .browser]
    }

    @MainActor
    static func show(_ source: MusicSource, _ on: Bool) {
        var list = shown.filter { $0 != source }
        if on { list.append(source) }
        ConfigStore.shared.musicSources = list.map(\.rawValue)
    }

    static func named(_ name: String?) -> MusicSource? {
        switch name {
        case nil: nil
        case "Spotify": .spotify
        case "Music", "Apple Music", "Музыка", "Музика": .music
        default: .browser
        }
    }

    @MainActor
    func open() {
        let workspace = NSWorkspace.shared
        let app: URL? = switch self {
        case .spotify: workspace.urlForApplication(withBundleIdentifier: PlayerApp.spotify.bundleID)
        case .music: workspace.urlForApplication(withBundleIdentifier: PlayerApp.music.bundleID)
        case .browser: URL(string: "https://music.youtube.com").flatMap { workspace.urlForApplication(toOpen: $0) }
        }
        if let app { workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) }
    }
}
