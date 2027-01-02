import SwiftUI
import ServiceManagement

/// The pages of the settings window. Each is a few groups of rows; the rows
/// themselves live in the files beside this one.
struct SettingsPane: View {
    enum Page: String, CaseIterable, Identifiable {
        case general, look, behavior, tabs, home, notch, events, power, weather, more
        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: localized("Basics")
            case .look: localized("Look")
            case .behavior: localized("Behavior")
            case .tabs: localized("Tabs")
            case .home: localized("Home Tiles")
            case .notch: localized("Standby")
            case .events: localized("Events")
            case .power: localized("Power")
            case .weather: localized("Weather")
            case .more: localized("Files and Screenshots")
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .look: "paintbrush"
            case .behavior: "eye"
            case .tabs: "square.grid.2x2"
            case .home: "house"
            case .notch: "capsule"
            case .events: "bell"
            case .power: "bolt"
            case .weather: "cloud"
            case .more: "folder"
            }
        }

        /// What is on the page, for the search: the words of its rows.
        @MainActor
        var words: String {
            let keys: [String] = switch self {
            case .general: [localized("Language"), localized("Launch at Login"), localized("Menu Bar Icon"), localized("Quit Krylo")]
            case .look: [localized("Accent"), localized("Color"), localized("Background"), localized("Island"), localized("Notch Glow"), localized("Blur"), localized("Dimming"), localized("Tile Opacity")]
            case .behavior: [localized("Open Delay"), localized("Keyboard Shortcuts"), localized("Displays"), localized("Privacy Mode"), localized("On the Music Tab"), "Spotify Apple Music"]
            case .tabs: NotchViewModel.Tab.allCases.map(\.title)
            case .home: HomeTile.allCases.map(\.title)
            case .notch: Standby.allCases.map(\.title) + [localized("Left of Notch")]
            case .events: [localized("Headphones Connected"), localized("Charging and Low Battery"), localized("Browser Downloads"), localized("Claude Chats"), localized("Claude Limits Running Out")]
            case .power: [localized("Queue"), localized("Warn Before"), localized("Notify Before a Cut")]
            case .weather: [localized("City")]
            case .more: [localized("Screenshots"), localized("Show Config File"), localized("Show Snippets File")]
            }
            return ([title] + keys).joined(separator: " ")
        }
    }

    let page: Page
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var shelf: ShelfStore
    @ObservedObject var weather: WeatherStore
    let screenshots: ScreenshotFolderWatcher
    @ObservedObject var config = ConfigStore.shared
    @Environment(\.krAccent) var accent

    /// The recorder asks for the keyboard of the window it is in; this one
    /// always has it.
    @State var wantsKeyboard = false
    @State var cityQuery = ""
    @State var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State var menuBarIconVisible = AppDelegate.isMenuBarIconVisible
    @State var saveClipboardImages = NotchViewModel.saveClipboardImagesEnabled
    @State var displayMode = NotchGeometry.displayMode
    @State var fullSizeNotch = NotchGeometry.drawsFullSizeNotch
    @State var openDelay = ConfigStore.shared.openDelay
    @State var language = InterfaceLanguage.chosen
    @State var watchScreenshotFolder = false
    @State var screenshotUsage: (files: Int, bytes: Int64) = (0, 0)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch page {
                case .general: generalPage
                case .look: lookPage
                case .behavior: behaviorPage
                case .tabs: TabOrderEditor(vm: vm)
                case .home: homePage
                case .notch: notchPage
                case .events: eventsPage
                case .power: powerPage
                case .weather: weatherPage
                case .more: morePage
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        // Live state, not a snapshot taken once at launch: System Settings can
        // flip Launch at Login from outside, and the folder can empty or fill
        // between visits (#11).
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            // Also flipped by a ⌘-drag off the bar, not only by the switch.
            menuBarIconVisible = AppDelegate.isMenuBarIconVisible
            saveClipboardImages = NotchViewModel.saveClipboardImagesEnabled
            displayMode = NotchGeometry.displayMode
            fullSizeNotch = NotchGeometry.drawsFullSizeNotch
            // `config.json` is meant to be edited by hand too.
            openDelay = ConfigStore.shared.openDelay
            watchScreenshotFolder = screenshots.isEnabled
            refreshUsage()
        }
    }

    // MARK: - Pages

    @ViewBuilder
    private var generalPage: some View {
        section {
            toggleRow(title: localized("Launch at Login"), isOn: launchAtLoginBinding)
            languageRow
            if language != InterfaceLanguage.launched { restartRow }
        }
        section {
            // Off means the same thing a ⌘-drag off the bar does (#5).
            toggleRow(title: localized("Show Menu Bar Icon"), isOn: menuBarIconVisibleBinding)
            menuBarIconRow
        }
        section {
            row(title: "Krylo \(Bundle.main.versionDescription)") {
                Button(localized("Quit Krylo")) { NSApp.terminate(nil) }
                    .buttonStyle(PillButtonStyle(height: 30, plain: Look.chip))
            }
        }
    }

    @ViewBuilder
    private var behaviorPage: some View {
        section {
            toggleRow(
                title: localized("Open on Hover"),
                note: localized("When off, the notch opens only with a click or a shortcut"),
                isOn: Binding(get: { config.openOnHover }, set: { config.openOnHover = $0 })
            )
            openDelayRow
                .disabled(!config.openOnHover)
                .opacity(config.openOnHover ? 1 : 0.4)
            PrivacyRow(privacy: vm.privacy)
        }
        section {
            displayModeRow
            toggleRow(title: localized("Full-Height Notch Without a Cutout"), isOn: fullSizeNotchBinding)
        }
        section {
            row(title: localized("On the Music Tab")) {
                HStack(spacing: 6) {
                    ForEach(MusicSource.allCases) { source in
                        let on = MusicSource.shown.contains(source)
                        Button { MusicSource.show(source, !on) } label: {
                            Text(verbatim: source.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(on ? Look.ink : Color.white)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(Capsule().fill(on ? accent : Look.chip))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        section {
            shortcutRow
            tabShortcutRow
            row(title: localized("Fold")) {
                Text(verbatim: "Esc").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            }
        }
    }

    @ViewBuilder
    private var notchPage: some View {
        StandbyPicker(vm: vm)
            .disabled(!config.liveActivity)
            .opacity(config.liveActivity ? 1 : 0.4)
        section {
            toggleRow(
                title: localized("Widen the Folded Notch"),
                note: localized("For music, timers and the display above"),
                isOn: Binding(get: { config.liveActivity }, set: { config.liveActivity = $0 })
            )
            companionRow
        }
    }

    @ViewBuilder
    private var eventsPage: some View {
        section {
            toggleRow(
                title: localized("Headphones Connected"),
                isOn: Binding(get: { config.eventHeadphones }, set: { config.eventHeadphones = $0 })
            )
            toggleRow(
                title: localized("Charging and Low Battery"),
                isOn: Binding(get: { config.eventCharging }, set: { config.eventCharging = $0 })
            )
            toggleRow(
                title: localized("Browser Downloads"),
                isOn: Binding(get: { config.eventDownloads }, set: { config.eventDownloads = $0 })
            )
            toggleRow(
                title: localized("Claude Chats"),
                isOn: Binding(get: { config.eventChats }, set: { config.eventChats = $0 })
            )
            toggleRow(
                title: localized("Claude Limits Running Out"),
                isOn: Binding(get: { config.eventLimits }, set: { config.eventLimits = $0 })
            )
            row(title: localized("Show how it looks")) {
                HStack(spacing: 6) {
                    ForEach(NotchEvents.Sample.allCases) { sample in
                        Button(sample.title) {
                            vm.fold()
                            vm.events.play(sample)
                        }
                        .buttonStyle(PillButtonStyle(height: 30, plain: Look.chip))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var powerPage: some View {
        section {
            powerQueueRow
            powerWarnRow
            row(title: localized("Show a warning")) {
                Button(localized("Try")) {
                    vm.fold()
                    vm.events.show(NotchEvent(
                        symbol: "bolt.fill", tint: accent, title: localized("The power goes off soon"),
                        detail: localized("%d min", config.powerWarnMinutes), progress: 0.3
                    ))
                }
                .buttonStyle(PillButtonStyle(height: 30, plain: Look.chip))
            }
        }
        section {
            toggleRow(
                title: localized("Warn in the Notch"),
                isOn: Binding(get: { config.powerWarnInNotch }, set: { config.powerWarnInNotch = $0 })
            )
            toggleRow(
                title: localized("Notify Before a Cut"),
                isOn: Binding(get: { config.powerNotify }, set: { config.powerNotify = $0 })
            )
            toggleRow(
                title: localized("Show While the Power Is Off"),
                isOn: Binding(get: { config.powerShowWhileOff }, set: { config.powerShowWhileOff = $0 })
            )
        }
        hint(localized("Power (Prykarpattyaoblenergo)"))
    }

    @ViewBuilder
    private var morePage: some View {
        section {
            toggleRow(title: localized("Save Clipboard Screenshots"), isOn: saveClipboardImagesBinding)
            toggleRow(title: localized("Watch Screenshots Folder"), isOn: watchScreenshotFolderBinding)
            actionRow(title: localized("Show Screenshots Folder")) { ScreenshotVault.reveal() }
            actionRow(title: clearTitle, disabled: screenshotUsage.files == 0) {
                ScreenshotVault.clear()
                shelf.load()
                // The files were just deleted, so the cards have to go with
                // them. Safe to look here: the vault lives in the app's own
                // folder, which macOS does not guard.
                shelf.refreshFromDisk()
                refreshUsage()
            }
        }
        section {
            actionRow(title: localized("Show Snippets File")) { vm.snippets.reveal() }
            // What lives in this file is documented in #67: everything that
            // makes sense on another Mac, in one place.
            if config.fileBroken { configBrokenNotice }
            actionRow(title: localized("Show Config File")) { ConfigStore.reveal() }
        }
    }

    var clearTitle: String {
        guard screenshotUsage.files > 0 else { return localized("Clear Screenshots Folder") }
        let size = ByteCountFormatter.string(fromByteCount: screenshotUsage.bytes, countStyle: .file)
        return localized("Clear Screenshots Folder (%@)", size)
    }

    var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { wants in
                do {
                    if wants {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    NSLog("Krylo: launch-at-login failed: \(error.localizedDescription)")
                }
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        )
    }

    var menuBarIconVisibleBinding: Binding<Bool> {
        Binding(
            get: { menuBarIconVisible },
            set: { wants in
                menuBarIconVisible = wants
                AppDelegate.isMenuBarIconVisible = wants
            }
        )
    }

    var saveClipboardImagesBinding: Binding<Bool> {
        Binding(
            get: { saveClipboardImages },
            set: { wants in
                saveClipboardImages = wants
                NotchViewModel.saveClipboardImagesEnabled = wants
            }
        )
    }

    /// Which screens get the notch. The panels are rebuilt on the spot, so
    /// the choice is its own confirmation.
    var displayModeRow: some View {
        HStack(spacing: 11) {
            Text(localized("Show On"))
                .font(.system(size: 14))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(NotchGeometry.DisplayMode.allCases, id: \.self) { mode in
                    let selected = mode == displayMode
                    Button {
                        displayMode = mode
                        NotchGeometry.displayMode = mode
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(selected ? Look.ink : Color.white)
                            .padding(.horizontal, 8)
                            .frame(height: 30)
                            .background(Capsule().fill(selected ? accent : Look.chip))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(minHeight: 44)
    }

    /// Where a display has no cutout, the notch is drawn as a thin strip along
    /// the top edge; this brings back the old one, the height of the menu bar.
    /// Panels rebuild on the spot, so the switch is its own confirmation.
    var fullSizeNotchBinding: Binding<Bool> {
        Binding(
            get: { fullSizeNotch },
            set: { wants in
                fullSizeNotch = wants
                NotchGeometry.drawsFullSizeNotch = wants
            }
        )
    }

    /// Takes effect on the next hover, on every screen: the pointer watchers
    /// read it each time they decide, so nothing has to be rebuilt.
    var openDelayBinding: Binding<Double> {
        Binding(
            get: { openDelay },
            set: { seconds in
                openDelay = seconds
                ConfigStore.shared.openDelay = seconds
            }
        )
    }

    /// Turning off is instant. Turning on goes through the Open panel first —
    /// `requestAccess` is itself the consent, so the switch only follows what
    /// actually happened once the panel closes, not the click that opened it.
    var watchScreenshotFolderBinding: Binding<Bool> {
        Binding(
            get: { watchScreenshotFolder },
            set: { wants in
                if wants {
                    screenshots.requestAccess { granted in watchScreenshotFolder = granted }
                } else {
                    screenshots.disable()
                    watchScreenshotFolder = false
                }
            }
        )
    }

    /// Off the main thread: walking the folder takes as long as the folder is
    /// big, and this is the thread the whole panel lives on (#11).
    func refreshUsage() {
        DispatchQueue.global(qos: .userInitiated).async {
            let usage = ScreenshotVault.usage()
            DispatchQueue.main.async { screenshotUsage = usage }
        }
    }
}
