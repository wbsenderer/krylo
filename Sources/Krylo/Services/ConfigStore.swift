import AppKit

/// Everything about Krylo that makes sense on somebody else's Mac, in one
/// file next to `snippets.json` and `notes.json` (#67).
///
/// Before this, the same handful of settings each kept their own place and
/// their own copy of "and what if the key isn't there yet": `showOnAllDisplays`
/// in `NotchGeometry`, `saveClipboardImages` in `NotchViewModel`, the privacy
/// sections in `PrivacyMode`, the teleprompter's speed and font size in
/// `TeleprompterStore`, and, freshest, the tab switches from #80. Harmless at
/// four; every new setting was the fifth spelling of the same question.
///
/// **What comes here.** What has meaning on another Mac. Shelf paths (content,
/// not configuration) and calendar overrides (tied to calendar identifiers on
/// this particular Mac) stay in `UserDefaults` — see #67 for the rule.
///
/// **Migration.** No file yet → built once from the old `UserDefaults` keys
/// and written. The old keys are then left alone: rolling back to a build
/// before this one loses a few switches rather than this app carrying two
/// sources of truth for one release (decided in #67).
@MainActor
final class ConfigStore: ObservableObject {
    private struct Teleprompter: Codable, Equatable {
        var speed: Double = 1
        var fontSize: Double = 30
    }

    /// Everything that came with the redesign, in one nested object: its
    /// decoder is as forgiving as the file's own, key by key.
    private struct Look: Codable, Equatable {
        var accent = "#FFB84D"
        var accentFromCover = false
        /// "notch" or "island".
        var shape = "notch"
        var backgroundBlur: Double = 0
        var backgroundDim: Double = 0.2
        var tileOpacity: Double = 1
        var openOnHover = true
        /// Home tiles in order, and the size each is set to.
        var homeTiles: [String] = HomeTile.defaultOrder
        var homeSizes: [String: Int] = [:]
        /// What the folded notch shows when nothing is going on.
        var standby = "clock"
        /// The two halves of the display put together by hand.
        var standbyLeft = "date"
        var standbyRight = "time"
        var activities: [String] = ["agent", "timer", "music", "countdown"]
        /// Those kept out of the folded notch.
        var activitiesOff: [String] = []
        var showLyrics = true
        /// nil until picked: then it goes by what is installed.
        var musicSources: [String]?
        var weatherCity = ""
        var weatherLatitude: Double = 0
        var weatherLongitude: Double = 0
        /// Bundle paths of the apps on the home page.
        var quickApps: [String] = []
        var stageStyle = "poster"
        var stageClock = true
        var stageGlow = true
        var paper = 0
        var typeSound = true
        var typeLamp = true
        var eventHeadphones = true
        var eventCharging = true
        var eventDownloads = true
        var eventChats = true
        /// Chats from the browser are wanted; an extension has been heard.
        var claudeChats = false
        var claudeMet = false
        /// The profile whose limits are watched, or nobody's.
        var claudeLimits = ""
        var eventLimits = true
        /// Limits as Claude's own page counts them: used, not left.
        var limitsAsUsed = false
        var financePin = ""
        /// Kinds of quotes that are switched off.
        var financeHidden: [String] = []
        /// Pairs of currency codes, "eur-uah".
        var converters = ["eur-usd", "eur-uah", "usd-uah"]

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = Look()
            accent = try c.decodeIfPresent(String.self, forKey: .accent) ?? d.accent
            accentFromCover = try c.decodeIfPresent(Bool.self, forKey: .accentFromCover) ?? d.accentFromCover
            shape = try c.decodeIfPresent(String.self, forKey: .shape) ?? d.shape
            backgroundBlur = try c.decodeIfPresent(Double.self, forKey: .backgroundBlur) ?? d.backgroundBlur
            backgroundDim = try c.decodeIfPresent(Double.self, forKey: .backgroundDim) ?? d.backgroundDim
            tileOpacity = try c.decodeIfPresent(Double.self, forKey: .tileOpacity) ?? d.tileOpacity
            openOnHover = try c.decodeIfPresent(Bool.self, forKey: .openOnHover) ?? d.openOnHover
            homeTiles = try c.decodeIfPresent([String].self, forKey: .homeTiles) ?? d.homeTiles
            homeSizes = try c.decodeIfPresent([String: Int].self, forKey: .homeSizes) ?? d.homeSizes
            standby = try c.decodeIfPresent(String.self, forKey: .standby) ?? d.standby
            standbyLeft = try c.decodeIfPresent(String.self, forKey: .standbyLeft) ?? d.standbyLeft
            standbyRight = try c.decodeIfPresent(String.self, forKey: .standbyRight) ?? d.standbyRight
            musicSources = try c.decodeIfPresent([String].self, forKey: .musicSources)
            activities = try c.decodeIfPresent([String].self, forKey: .activities) ?? d.activities
            activitiesOff = try c.decodeIfPresent([String].self, forKey: .activitiesOff) ?? d.activitiesOff
            showLyrics = try c.decodeIfPresent(Bool.self, forKey: .showLyrics) ?? d.showLyrics
            weatherCity = try c.decodeIfPresent(String.self, forKey: .weatherCity) ?? d.weatherCity
            weatherLatitude = try c.decodeIfPresent(Double.self, forKey: .weatherLatitude) ?? d.weatherLatitude
            weatherLongitude = try c.decodeIfPresent(Double.self, forKey: .weatherLongitude) ?? d.weatherLongitude
            quickApps = try c.decodeIfPresent([String].self, forKey: .quickApps) ?? d.quickApps
            stageStyle = try c.decodeIfPresent(String.self, forKey: .stageStyle) ?? d.stageStyle
            stageClock = try c.decodeIfPresent(Bool.self, forKey: .stageClock) ?? d.stageClock
            stageGlow = try c.decodeIfPresent(Bool.self, forKey: .stageGlow) ?? d.stageGlow
            paper = try c.decodeIfPresent(Int.self, forKey: .paper) ?? d.paper
            typeSound = try c.decodeIfPresent(Bool.self, forKey: .typeSound) ?? d.typeSound
            typeLamp = try c.decodeIfPresent(Bool.self, forKey: .typeLamp) ?? d.typeLamp
            eventHeadphones = try c.decodeIfPresent(Bool.self, forKey: .eventHeadphones) ?? d.eventHeadphones
            eventCharging = try c.decodeIfPresent(Bool.self, forKey: .eventCharging) ?? d.eventCharging
            eventDownloads = try c.decodeIfPresent(Bool.self, forKey: .eventDownloads) ?? d.eventDownloads
            eventChats = try c.decodeIfPresent(Bool.self, forKey: .eventChats) ?? d.eventChats
            claudeChats = try c.decodeIfPresent(Bool.self, forKey: .claudeChats) ?? d.claudeChats
            claudeMet = try c.decodeIfPresent(Bool.self, forKey: .claudeMet) ?? d.claudeMet
            claudeLimits = try c.decodeIfPresent(String.self, forKey: .claudeLimits) ?? d.claudeLimits
            eventLimits = try c.decodeIfPresent(Bool.self, forKey: .eventLimits) ?? d.eventLimits
            limitsAsUsed = try c.decodeIfPresent(Bool.self, forKey: .limitsAsUsed) ?? d.limitsAsUsed
            financePin = try c.decodeIfPresent(String.self, forKey: .financePin) ?? d.financePin
            financeHidden = try c.decodeIfPresent([String].self, forKey: .financeHidden) ?? d.financeHidden
            converters = try c.decodeIfPresent([String].self, forKey: .converters) ?? d.converters
        }
    }

    private struct File: Codable, Equatable {
        var showOnAllDisplays = true
        var saveClipboardImages = true
        var privacy: [String] = []
        var teleprompter = Teleprompter()
        var hiddenTabs: [String] = []
        /// Tab order on each rail, as dragged in Settings. Empty for the
        /// built-in order.
        var railLeft: [String] = []
        var railRight: [String] = []
        /// `Shortcut.none` when cleared, rather than nil: an absent key decodes
        /// to the default, and a cleared shortcut must not come back.
        var hotkeyPanel: Shortcut = Shortcut.defaultPanel
        /// Modifiers held with 1…9, 0 to jump to a tab; 0 for none.
        var hotkeyTabModifiers: UInt = Shortcut.defaultTabModifiers
        var fullSizeDrawnNotch = false
        /// "all", "builtin" or "external"; empty until chosen, then the old
        /// all-displays switch decides.
        var displayMode = ""
        var openDelay: Double = 0.2
        var panelBackground = "black"
        var menuBarIcon = "krylo.feather"
        var liveActivity = true
        var notchGlow = "cover"
        var glowSpeed: Double = 120
        var glowIntensity: Double = 1
        var notchCompanion = "cover"
        var showClock = true
        var powerQueue = "2.2"
        var powerWarnMinutes = 10
        var powerWarnInNotch = true
        var powerShowWhileOff = false
        var powerNotify = true
        var look = Look()

        init() {}

        /// Every key optional, falling back to the default above. The
        /// synthesized decoder treats a key it does not find as a broken
        /// file, so the first setting added after release would have turned
        /// every existing `config.json` read-only in one go — the file written
        /// by the previous version simply does not have it.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let d = File()
            showOnAllDisplays = try c.decodeIfPresent(Bool.self, forKey: .showOnAllDisplays) ?? d.showOnAllDisplays
            saveClipboardImages = try c.decodeIfPresent(Bool.self, forKey: .saveClipboardImages) ?? d.saveClipboardImages
            privacy = try c.decodeIfPresent([String].self, forKey: .privacy) ?? d.privacy
            teleprompter = try c.decodeIfPresent(Teleprompter.self, forKey: .teleprompter) ?? d.teleprompter
            hiddenTabs = try c.decodeIfPresent([String].self, forKey: .hiddenTabs) ?? d.hiddenTabs
            railLeft = try c.decodeIfPresent([String].self, forKey: .railLeft) ?? d.railLeft
            railRight = try c.decodeIfPresent([String].self, forKey: .railRight) ?? d.railRight
            hotkeyPanel = try c.decodeIfPresent(Shortcut.self, forKey: .hotkeyPanel) ?? d.hotkeyPanel
            hotkeyTabModifiers = try c.decodeIfPresent(UInt.self, forKey: .hotkeyTabModifiers) ?? d.hotkeyTabModifiers
            fullSizeDrawnNotch = try c.decodeIfPresent(Bool.self, forKey: .fullSizeDrawnNotch) ?? d.fullSizeDrawnNotch
            displayMode = try c.decodeIfPresent(String.self, forKey: .displayMode) ?? d.displayMode
            openDelay = try c.decodeIfPresent(Double.self, forKey: .openDelay) ?? d.openDelay
            panelBackground = try c.decodeIfPresent(String.self, forKey: .panelBackground) ?? d.panelBackground
            menuBarIcon = try c.decodeIfPresent(String.self, forKey: .menuBarIcon) ?? d.menuBarIcon
            liveActivity = try c.decodeIfPresent(Bool.self, forKey: .liveActivity) ?? d.liveActivity
            notchGlow = try c.decodeIfPresent(String.self, forKey: .notchGlow) ?? d.notchGlow
            glowSpeed = try c.decodeIfPresent(Double.self, forKey: .glowSpeed) ?? d.glowSpeed
            glowIntensity = try c.decodeIfPresent(Double.self, forKey: .glowIntensity) ?? d.glowIntensity
            notchCompanion = try c.decodeIfPresent(String.self, forKey: .notchCompanion) ?? d.notchCompanion
            showClock = try c.decodeIfPresent(Bool.self, forKey: .showClock) ?? d.showClock
            powerQueue = try c.decodeIfPresent(String.self, forKey: .powerQueue) ?? d.powerQueue
            powerWarnMinutes = try c.decodeIfPresent(Int.self, forKey: .powerWarnMinutes) ?? d.powerWarnMinutes
            powerWarnInNotch = try c.decodeIfPresent(Bool.self, forKey: .powerWarnInNotch) ?? d.powerWarnInNotch
            powerShowWhileOff = try c.decodeIfPresent(Bool.self, forKey: .powerShowWhileOff) ?? d.powerShowWhileOff
            powerNotify = try c.decodeIfPresent(Bool.self, forKey: .powerNotify) ?? d.powerNotify
            if let saved = try c.decodeIfPresent(Look.self, forKey: .look) {
                look = saved
            } else {
                // Before the redesign the folded notch had one switch: clock
                // or nothing.
                look = d.look
                look.standby = showClock ? "clock" : "off"
            }
        }
    }

    static let shared = ConfigStore()

    /// `~/Library/Application Support/Krylo/config.json`.
    static let file = Support.file("config.json")

    /// True when the file exists but cannot be parsed — same meaning and the
    /// same consequence as `SnippetStore.fileBroken` (#7): reading stays
    /// honest, and writing stops rather than paving over a hand edit gone
    /// wrong.
    @Published private(set) var fileBroken = false

    private var value: File

    private init() {
        if let data = try? Data(contentsOf: Self.file) {
            do {
                value = try JSONDecoder().decode(File.self, from: data)
            } catch {
                value = File()
                fileBroken = true
                NSLog("Krylo: config.json is not readable: \(error.localizedDescription)")
            }
        } else {
            // Nothing on disk yet, so nothing to protect — assembled from
            // whatever the old keys already say and written straight away.
            value = Self.migrated()
            write(value)
        }
    }

    // MARK: - Settings

    /// Persisted switch for every display past the first. Defaults to on: the
    /// panel is meant to be wherever the pointer is, so this is the way to
    /// pull it back to one screen, not the way to ask for the rest.
    var showOnAllDisplays: Bool {
        get { value.showOnAllDisplays }
        set { value.showOnAllDisplays = newValue; persist() }
    }

    /// Which displays get the notch: every one, only the Mac's own screen, or
    /// only external monitors. Before this was a choice it was the switch
    /// above, so an unset value reads it: on meant every display, off meant
    /// the Mac's own.
    var displayMode: String {
        get { value.displayMode.isEmpty ? (value.showOnAllDisplays ? "all" : "builtin") : value.displayMode }
        set {
            value.displayMode = newValue
            value.showOnAllDisplays = newValue == "all"
            persist()
        }
    }

    /// Brings back the notch drawn the full height of the menu bar on displays
    /// without a cutout. Off by default: see `NotchGeometry.collapsedDepth`.
    var fullSizeDrawnNotch: Bool {
        get { value.fullSizeDrawnNotch }
        set { value.fullSizeDrawnNotch = newValue; persist() }
    }

    /// Seconds the pointer has to stay on the notch before the panel opens.
    /// 0.2 by default — see `NotchScreenPanel.build` for why not less. A
    /// setting because the line between "came to open it" and "overshot on
    /// the way to a tab" runs through somebody's hand and habits: whoever
    /// never aims at tabs under the notch can have it back at 50 ms, whoever
    /// still catches it by accident can push it further.
    ///
    /// Held to `openDelayRange` on the way out. The file is edited by hand
    /// too (#67), and `10` typed for milliseconds is ten seconds — a panel
    /// that practically never opens, guarding the one switch that could fix
    /// it. Clamped here, the pointer watcher and the slider both get a sane
    /// number, and the file cannot ask for what the screen does not show.
    var openDelay: Double {
        get { min(max(value.openDelay, Self.openDelayRange.lowerBound), Self.openDelayRange.upperBound) }
        set { value.openDelay = newValue; persist() }
    }

    /// `PanelBackgroundStyle.rawValue`. Kept as a string for the same reason
    /// as `hiddenTabs`. The only setting here that a view draws straight from,
    /// so it announces its own change — the rest are copied into `@State`.
    var panelBackground: String {
        get { value.panelBackground }
        set {
            objectWillChange.send()
            value.panelBackground = newValue
            persist()
        }
    }

    /// An SF Symbol name, or `file:<name>` for a picture in the support
    /// folder — see `MenuBarIcon`. Announces its change for the same reason
    /// as `panelBackground`: the picker in Settings draws straight from it.
    var menuBarIcon: String {
        get { value.menuBarIcon }
        set {
            objectWillChange.send()
            value.menuBarIcon = newValue
            persist()
        }
    }

    /// The folded notch widening to show the playing track — see
    /// `LiveActivityView`. On by default: it is the point of the feature.
    var liveActivity: Bool {
        get { value.liveActivity }
        set {
            objectWillChange.send()
            value.liveActivity = newValue
            persist()
        }
    }

    /// `NotchGlow.Style.rawValue`: the light around the widened notch while
    /// music plays. Announces its change, like `panelBackground`.
    var notchGlow: String {
        get { value.notchGlow }
        set {
            objectWillChange.send()
            value.notchGlow = newValue
            persist()
        }
    }

    /// Beats per minute of the glow's pulse. Clamped on the way out, like
    /// `openDelay`: the file is edited by hand too.
    var glowSpeed: Double {
        get { min(max(value.glowSpeed, Self.glowSpeedRange.lowerBound), Self.glowSpeedRange.upperBound) }
        set {
            objectWillChange.send()
            value.glowSpeed = newValue
            persist()
        }
    }

    static let glowSpeedRange: ClosedRange<Double> = 60...180

    /// How bright and how wide the glow is; 1 is the original.
    var glowIntensity: Double {
        get { min(max(value.glowIntensity, Self.glowIntensityRange.lowerBound), Self.glowIntensityRange.upperBound) }
        set {
            objectWillChange.send()
            value.glowIntensity = newValue
            persist()
        }
    }

    static let glowIntensityRange: ClosedRange<Double> = 0.3...2

    /// `NotchCompanion.rawValue`: cover or penguin in the left wing.
    var notchCompanion: String {
        get { value.notchCompanion }
        set {
            objectWillChange.send()
            value.notchCompanion = newValue
            persist()
        }
    }

    /// With nothing else going on, the folded notch shows the date and the
    /// time — the penguin standing in for the date when it is the companion.
    var showClock: Bool {
        get { value.showClock }
        set { objectWillChange.send(); value.showClock = newValue; persist() }
    }

    /// Prykarpattyaoblenergo queue whose schedule the Power tab follows.
    var powerQueue: String {
        get { value.powerQueue }
        set { objectWillChange.send(); value.powerQueue = newValue; persist() }
    }

    /// How long before a scheduled cut the notch warns.
    var powerWarnMinutes: Int {
        get { max(1, value.powerWarnMinutes) }
        set { objectWillChange.send(); value.powerWarnMinutes = newValue; persist() }
    }

    static let powerWarnChoices = [5, 10, 15, 30]

    var powerWarnInNotch: Bool {
        get { value.powerWarnInNotch }
        set { objectWillChange.send(); value.powerWarnInNotch = newValue; persist() }
    }

    /// A macOS notification before each cut, as early as the notch warning.
    var powerNotify: Bool {
        get { value.powerNotify }
        set { objectWillChange.send(); value.powerNotify = newValue; persist() }
    }

    /// The folded notch shows when the power is due back while it is off.
    var powerShowWhileOff: Bool {
        get { value.powerShowWhileOff }
        set { objectWillChange.send(); value.powerShowWhileOff = newValue; persist() }
    }

    /// What the slider offers, and so all `openDelay` can be.
    static let openDelayRange: ClosedRange<Double> = 0.05...0.6

    /// Off switch for people who copy images all day and do not want them
    /// kept. Defaults to on: the feature is the reason the folder exists.
    var saveClipboardImages: Bool {
        get { value.saveClipboardImages }
        set { value.saveClipboardImages = newValue; persist() }
    }

    /// Raw `PrivacyMode.Section` values. Kept as strings here rather than that
    /// type so this store does not need to know about it — the same reason
    /// `hiddenTabs` below is `[String]` and not `[NotchViewModel.Tab]`.
    var privacy: [String] {
        get { value.privacy }
        set { value.privacy = newValue; persist() }
    }

    var teleprompterSpeed: Double {
        get { value.teleprompter.speed }
        set { value.teleprompter.speed = newValue; persist() }
    }

    var teleprompterFontSize: Double {
        get { value.teleprompter.fontSize }
        set { value.teleprompter.fontSize = newValue; persist() }
    }

    /// Tabs switched off in Settings (#80), by `Tab.rawValue`. Kept as the set
    /// of what is off rather than what is on, so a tab added in a later
    /// version shows up for everyone instead of arriving hidden.
    var railLeft: [String] {
        get { value.railLeft }
        set { value.railLeft = newValue; persist() }
    }

    var railRight: [String] {
        get { value.railRight }
        set { value.railRight = newValue; persist() }
    }

    /// Opens and closes the panel from anywhere; nil for none.
    var hotkeyPanel: Shortcut? {
        get { value.hotkeyPanel.isNone ? nil : value.hotkeyPanel }
        set { objectWillChange.send(); value.hotkeyPanel = newValue ?? .none; persist() }
    }

    var hotkeyTabModifiers: UInt {
        get { value.hotkeyTabModifiers }
        set { objectWillChange.send(); value.hotkeyTabModifiers = newValue; persist() }
    }

    var hiddenTabs: [String] {
        get { value.hiddenTabs }
        set { value.hiddenTabs = newValue; persist() }
    }

    // MARK: - Look and the newer tabs

    /// All of these are drawn from directly, so each announces its change.
    private func change(_ edit: (inout Look) -> Void) {
        objectWillChange.send()
        edit(&value.look)
        persistSoon()
    }

    /// Sliders move many times a second; the file is written when they rest.
    private let saves = DebouncedWrite(after: 0.4)

    private func persistSoon() {
        saves.schedule { [weak self] in self?.persist() }
    }

    func flush() { saves.flush() }

    var accent: String {
        get { value.look.accent }
        set { change { $0.accent = newValue } }
    }
    var accentFromCover: Bool {
        get { value.look.accentFromCover }
        set { change { $0.accentFromCover = newValue } }
    }
    var shape: String {
        get { value.look.shape }
        set { change { $0.shape = newValue } }
    }
    var backgroundBlur: Double {
        get { value.look.backgroundBlur }
        set { change { $0.backgroundBlur = newValue } }
    }
    var backgroundDim: Double {
        get { value.look.backgroundDim }
        set { change { $0.backgroundDim = newValue } }
    }
    var tileOpacity: Double {
        get { value.look.tileOpacity }
        set { change { $0.tileOpacity = newValue } }
    }
    var openOnHover: Bool {
        get { value.look.openOnHover }
        set { change { $0.openOnHover = newValue } }
    }
    var homeTiles: [String] {
        get { value.look.homeTiles }
        set { change { $0.homeTiles = newValue } }
    }
    var homeSizes: [String: Int] {
        get { value.look.homeSizes }
        set { change { $0.homeSizes = newValue } }
    }
    var standby: String {
        get { value.look.standby }
        set { change { $0.standby = newValue } }
    }
    var standbyLeft: String {
        get { value.look.standbyLeft }
        set { change { $0.standbyLeft = newValue } }
    }
    var standbyRight: String {
        get { value.look.standbyRight }
        set { change { $0.standbyRight = newValue } }
    }
    var musicSources: [String]? {
        get { value.look.musicSources }
        set { change { $0.musicSources = newValue } }
    }
    var activitiesOff: [String] {
        get { value.look.activitiesOff }
        set { change { $0.activitiesOff = newValue } }
    }
    var activities: [String] {
        get { value.look.activities }
        set { change { $0.activities = newValue } }
    }
    var showLyrics: Bool {
        get { value.look.showLyrics }
        set { change { $0.showLyrics = newValue } }
    }
    var weatherCity: String {
        get { value.look.weatherCity }
        set { change { $0.weatherCity = newValue } }
    }
    var weatherLatitude: Double {
        get { value.look.weatherLatitude }
        set { change { $0.weatherLatitude = newValue } }
    }
    var weatherLongitude: Double {
        get { value.look.weatherLongitude }
        set { change { $0.weatherLongitude = newValue } }
    }
    var quickApps: [String] {
        get { value.look.quickApps }
        set { change { $0.quickApps = newValue } }
    }
    var stageStyle: String {
        get { value.look.stageStyle }
        set { change { $0.stageStyle = newValue } }
    }
    var stageClock: Bool {
        get { value.look.stageClock }
        set { change { $0.stageClock = newValue } }
    }
    var stageGlow: Bool {
        get { value.look.stageGlow }
        set { change { $0.stageGlow = newValue } }
    }
    var paper: Int {
        get { value.look.paper }
        set { change { $0.paper = newValue } }
    }
    var typeSound: Bool {
        get { value.look.typeSound }
        set { change { $0.typeSound = newValue } }
    }
    var typeLamp: Bool {
        get { value.look.typeLamp }
        set { change { $0.typeLamp = newValue } }
    }
    var eventHeadphones: Bool {
        get { value.look.eventHeadphones }
        set { change { $0.eventHeadphones = newValue } }
    }
    var eventCharging: Bool {
        get { value.look.eventCharging }
        set { change { $0.eventCharging = newValue } }
    }
    var eventChats: Bool {
        get { value.look.eventChats }
        set { change { $0.eventChats = newValue } }
    }
    var claudeChats: Bool {
        get { value.look.claudeChats }
        set { change { $0.claudeChats = newValue } }
    }
    var claudeLimits: String {
        get { value.look.claudeLimits }
        set { change { $0.claudeLimits = newValue } }
    }
    var limitsAsUsed: Bool {
        get { value.look.limitsAsUsed }
        set { change { $0.limitsAsUsed = newValue } }
    }
    var eventLimits: Bool {
        get { value.look.eventLimits }
        set { change { $0.eventLimits = newValue } }
    }
    var claudeMet: Bool {
        get { value.look.claudeMet }
        set { change { $0.claudeMet = newValue } }
    }
    var eventDownloads: Bool {
        get { value.look.eventDownloads }
        set { change { $0.eventDownloads = newValue } }
    }
    var financeHidden: [String] {
        get { value.look.financeHidden }
        set { change { $0.financeHidden = newValue } }
    }
    var converters: [String] {
        get { value.look.converters }
        set { change { $0.converters = newValue } }
    }
    var financePin: String {
        get { value.look.financePin }
        set { change { $0.financePin = newValue } }
    }

    // MARK: - Migration

    /// Reads the five places these settings used to live. Each guard mirrors
    /// exactly what that setting's own `object(forKey:) != nil` check used to
    /// do, so a Mac with none of these keys set gets the same defaults as
    /// before and a Mac with some of them set keeps exactly those.
    private static func migrated() -> File {
        let defaults = UserDefaults.standard
        var file = File()
        if defaults.object(forKey: "showOnAllDisplays") != nil {
            file.showOnAllDisplays = defaults.bool(forKey: "showOnAllDisplays")
        }
        if defaults.object(forKey: "saveClipboardImages") != nil {
            file.saveClipboardImages = defaults.bool(forKey: "saveClipboardImages")
        }
        if let sections = defaults.array(forKey: "privacyMode.sections") as? [String] {
            file.privacy = sections
        } else if defaults.bool(forKey: "privacyMode") {
            // The legacy switch covered everything or nothing — see
            // `PrivacyMode.init` before this store existed.
            file.privacy = ["clipboard", "snippets", "calendar", "notes"]
        }
        if let speed = defaults.object(forKey: "teleprompter.speed") as? Double {
            file.teleprompter.speed = speed
        }
        if let fontSize = defaults.object(forKey: "teleprompter.fontSize") as? Double {
            file.teleprompter.fontSize = fontSize
        }
        if let hidden = defaults.stringArray(forKey: "hiddenTabs") {
            file.hiddenTabs = hidden
        }
        return file
    }

    // MARK: - Storage

    private func persist() {
        write(value)
    }

    /// Pretty-printed, and slashes left alone — same reason as
    /// `snippets.json`: this file is meant to be opened, edited by hand, and
    /// handed to somebody else's Mac.
    private func write(_ file: File) {
        guard !fileBroken else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        do {
            try encoder.encode(file).write(to: Self.file, options: .atomic)
        } catch {
            NSLog("Krylo: cannot write config.json: \(error.localizedDescription)")
        }
    }

    static func reveal() {
        if !FileManager.default.fileExists(atPath: file.path) {
            shared.write(shared.value)
        }
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }
}
