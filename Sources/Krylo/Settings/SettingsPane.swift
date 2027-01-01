import SwiftUI
import ServiceManagement

/// The pages of the settings window. Each is a few groups of rows; the rows
/// themselves live in the files beside this one.
struct SettingsPane: View {
    enum Page: String, CaseIterable, Identifiable {
        case general, look, behavior, tabs, home, notch, events, power, more
        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: localized("General")
            case .look: localized("Look")
            case .behavior: localized("Opening and Keys")
            case .tabs: localized("Tabs")
            case .home: localized("Home Page")
            case .notch: localized("Folded Notch")
            case .events: localized("Events")
            case .power: localized("Power")
            case .more: localized("Files and Screenshots")
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .look: "paintpalette"
            case .behavior: "cursorarrow.rays"
            case .tabs: "rectangle.grid.1x2"
            case .home: "house"
            case .notch: "rectangle.topthird.inset.filled"
            case .events: "bell"
            case .power: "bolt"
            case .more: "folder"
            }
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
            VStack(alignment: .leading, spacing: 20) {
                switch page {
                case .general: generalPage
                case .look: lookPage
                case .behavior: behaviorPage
                case .tabs: TabOrderEditor(vm: vm)
                case .home: homePage
                case .notch: notchPage
                case .events: eventsPage
                case .power: powerPage
                case .more: morePage
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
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
        section(localized("Application")) {
            toggleRow(symbol: "arrow.forward.to.line", title: localized("Launch at Login"), isOn: launchAtLoginBinding)
            languageRow
            if language != InterfaceLanguage.launched { restartRow }
        }
        section(localized("Menu Bar Icon")) {
            // Off means the same thing a ⌘-drag off the bar does (#5).
            toggleRow(symbol: "eye.fill", title: localized("Show Menu Bar Icon"), isOn: menuBarIconVisibleBinding)
            menuBarIconRow
        }
        section("Krylo") {
            actionRow(symbol: "power", title: localized("Quit Krylo")) { NSApp.terminate(nil) }
        }
        Text(verbatim: "Krylo \(Bundle.main.versionDescription)")
            .font(.system(size: 12.5, weight: .medium).monospacedDigit())
            .foregroundStyle(Look.text2)
            .textSelection(.enabled)
            .padding(.leading, 12)
    }

    @ViewBuilder
    private var behaviorPage: some View {
        section(localized("Opening")) {
            toggleRow(
                symbol: "cursorarrow.motionlines",
                title: localized("Open When the Pointer Comes Near"),
                isOn: Binding(get: { config.openOnHover }, set: { config.openOnHover = $0 })
            )
            openDelayRow
                .disabled(!config.openOnHover)
                .opacity(config.openOnHover ? 1 : 0.4)
        }
        if !config.openOnHover { hint(localized("The notch opens with a click or a keyboard shortcut.")) }
        section(localized("Keyboard Shortcuts")) {
            shortcutRow
            tabShortcutRow
        }
        section(localized("Displays")) {
            displayModeRow
            toggleRow(
                symbol: "rectangle.topthird.inset.filled",
                title: localized("Full-Height Notch Without a Cutout"),
                isOn: fullSizeNotchBinding
            )
        }
    }

    @ViewBuilder
    private var notchPage: some View {
        section(localized("When Nothing Is Going On")) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Standby.allCases) { kind in
                    choice(kind.symbol, kind.title, on: config.standby == kind.rawValue) {
                        config.standby = kind.rawValue
                    }
                }
            }
            .padding(6)
        }
        .disabled(!config.liveActivity)
        .opacity(config.liveActivity ? 1 : 0.4)
        section(localized("Music and Timers")) {
            toggleRow(
                symbol: "waveform",
                title: localized("Widen the Folded Notch"),
                isOn: Binding(get: { config.liveActivity }, set: { config.liveActivity = $0 })
            )
            companionRow
            glowRow
            glowSlider(
                symbol: "metronome",
                title: localized("Glow Speed"),
                value: Binding(get: { config.glowSpeed }, set: { config.glowSpeed = $0 }),
                range: ConfigStore.glowSpeedRange,
                step: 5,
                label: localized("%d BPM", Int(config.glowSpeed.rounded()))
            )
            glowSlider(
                symbol: "sun.max",
                title: localized("Glow Strength"),
                value: Binding(get: { config.glowIntensity }, set: { config.glowIntensity = $0 }),
                range: ConfigStore.glowIntensityRange,
                step: 0.1,
                label: "\(Int((config.glowIntensity * 100).rounded())) %"
            )
        }
        hint(localized("What wins when several things are on at once is set on the Activity tab."))
    }

    @ViewBuilder
    private var eventsPage: some View {
        section(localized("Show Under the Notch")) {
            toggleRow(
                symbol: "headphones", title: localized("Headphones Connected"),
                isOn: Binding(get: { config.eventHeadphones }, set: { config.eventHeadphones = $0 })
            )
            toggleRow(
                symbol: "battery.100percent.bolt", title: localized("Charging and Low Battery"),
                isOn: Binding(get: { config.eventCharging }, set: { config.eventCharging = $0 })
            )
            toggleRow(
                symbol: "arrow.down.circle", title: localized("Browser Downloads"),
                isOn: Binding(get: { config.eventDownloads }, set: { config.eventDownloads = $0 })
            )
        }
        Button(localized("Show an Example")) {
            vm.fold()
            vm.events.show(NotchEvent(
                symbol: "headphones", tint: Look.sky, title: "AirPods Pro", detail: localized("Connected")
            ))
        }
        .buttonStyle(PillButtonStyle(height: 32))
    }

    @ViewBuilder
    private var powerPage: some View {
        section(localized("Power (Prykarpattyaoblenergo)")) {
            powerQueueRow
            toggleRow(
                symbol: "bolt.badge.clock",
                title: localized("Warn in the Notch"),
                isOn: Binding(get: { config.powerWarnInNotch }, set: { config.powerWarnInNotch = $0 })
            )
            toggleRow(
                symbol: "bell.badge",
                title: localized("Notify Before a Cut"),
                isOn: Binding(get: { config.powerNotify }, set: { config.powerNotify = $0 })
            )
            powerWarnRow
            toggleRow(
                symbol: "bolt.slash",
                title: localized("Show While the Power Is Off"),
                isOn: Binding(get: { config.powerShowWhileOff }, set: { config.powerShowWhileOff = $0 })
            )
        }
    }

    @ViewBuilder
    private var morePage: some View {
        section(localized("Screenshots")) {
            toggleRow(
                symbol: "photo.on.rectangle",
                title: localized("Save Clipboard Screenshots"),
                isOn: saveClipboardImagesBinding
            )
            toggleRow(symbol: "eye", title: localized("Watch Screenshots Folder"), isOn: watchScreenshotFolderBinding)
            actionRow(symbol: "folder", title: localized("Show Screenshots Folder")) { ScreenshotVault.reveal() }
            actionRow(symbol: "trash", title: clearTitle, disabled: screenshotUsage.files == 0) {
                ScreenshotVault.clear()
                shelf.load()
                // The files were just deleted, so the cards have to go with
                // them. Safe to look here: the vault lives in the app's own
                // folder, which macOS does not guard.
                shelf.refreshFromDisk()
                refreshUsage()
            }
        }
        section(localized("Files")) {
            actionRow(symbol: "doc.text", title: localized("Show Snippets File")) { vm.snippets.reveal() }
            // What lives in this file is documented in #67: everything that
            // makes sense on another Mac, in one place.
            if config.fileBroken { configBrokenNotice }
            actionRow(symbol: "gearshape", title: localized("Show Config File")) { ConfigStore.reveal() }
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
                    NSLog("Cyclop: launch-at-login failed: \(error.localizedDescription)")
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
            Image(systemName: "display.2")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(localized("Show On"))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                ForEach(NotchGeometry.DisplayMode.allCases, id: \.self) { mode in
                    let selected = mode == displayMode
                    Button {
                        displayMode = mode
                        NotchGeometry.displayMode = mode
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(selected ? Color.white : Theme.secondary)
                            .padding(.horizontal, 8)
                            .frame(height: 27)
                            .background(Capsule().fill(selected ? Look.control : Color.clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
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
