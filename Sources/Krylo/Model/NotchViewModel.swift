import AppKit
import Combine

@MainActor
final class NotchViewModel: ObservableObject {
    /// Order here is the order on the dock until it is dragged in Settings.
    enum Tab: String, CaseIterable, Identifiable {
        case home, media, power, calendar, mail, tasks, countdown, currency, shelf, clipboard, notes, snippets
        case translate, teleprompter, typewriter, tools, activity, agent
        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .home: return "house"
            case .media: return "music.note"
            case .calendar: return "calendar"
            case .tasks: return "checklist"
            case .countdown: return "hourglass"
            case .currency: return "chart.line.uptrend.xyaxis"
            case .shelf: return "tray"
            case .clipboard: return "list.clipboard"
            case .snippets: return "text.badge.star"
            case .notes: return "square.and.pencil"
            case .mail: return "envelope"
            case .power: return "bolt"
            case .translate: return "translate"
            case .teleprompter: return "text.aligncenter"
            case .typewriter: return "printer"
            case .tools: return "wrench.adjustable"
            case .activity: return "waveform.path.ecg"
            case .agent: return "sparkles"
            }
        }

        var title: String {
            switch self {
            case .home: return localized("Home")
            case .media: return localized("Music")
            case .calendar: return localized("Calendar")
            case .tasks: return localized("Tasks")
            case .countdown: return localized("Countdown")
            case .currency: return localized("Finance")
            case .shelf: return localized("Shelf")
            case .clipboard: return localized("Clipboard")
            case .snippets: return localized("Snippets")
            case .notes: return localized("Notes")
            case .mail: return localized("Mail")
            case .power: return localized("Power")
            case .translate: return localized("Translate")
            case .teleprompter: return localized("Teleprompter")
            case .typewriter: return localized("Typewriter")
            case .tools: return localized("Tools")
            case .activity: return localized("Activity")
            case .agent: return localized("AI")
            }
        }

        /// Tabs with a field in them. Landing on one hands it the keyboard, so
        /// that arriving and typing is a single move.
        var needsKeyboard: Bool {
            switch self {
            case .translate, .currency, .snippets, .notes, .tasks, .countdown, .typewriter, .tools: true
            default: false
            }
        }

        /// Every tab can be taken off the dock except the one to land on.
        var canHide: Bool { self != .home }

        /// Width of the panel and height of the content under the header.
        /// Home and music are worked out elsewhere: theirs depend on what
        /// they hold.
        var contentSize: CGSize {
            switch self {
            case .home: CGSize(width: 840, height: 260)
            case .media: CGSize(width: 470, height: 206)
            case .power: CGSize(width: 720, height: 316)
            case .calendar: CGSize(width: 720, height: 286)
            case .mail: CGSize(width: 640, height: 276)
            case .tasks: CGSize(width: 600, height: 276)
            case .countdown: CGSize(width: 620, height: 228)
            case .currency: CGSize(width: 740, height: 306)
            case .shelf: CGSize(width: 640, height: 196)
            case .clipboard: CGSize(width: 780, height: 272)
            case .notes: CGSize(width: 680, height: 276)
            case .snippets: CGSize(width: 640, height: 236)
            case .translate: CGSize(width: 680, height: 214)
            case .teleprompter: CGSize(width: 680, height: 326)
            case .typewriter: CGSize(width: 780, height: 344)
            case .tools: CGSize(width: 720, height: 304)
            case .activity: CGSize(width: 600, height: 304)
            case .agent: CGSize(width: 600, height: 262)
            }
        }
    }

    /// Size of the panel for a tab, header included. Home grows with its
    /// tiles, music with its lyrics.
    func bodySize(for tab: Tab, header: CGFloat) -> CGSize {
        var size = tab.contentSize
        switch tab {
        case .home:
            size.height = HomeGrid.height(rows: HomeGrid.pack(homeSpans).rows) + (isEditingHome ? 42 : 0)
        case .media:
            if ConfigStore.shared.showLyrics, media.track != nil { size.height += 128 }
        case .power:
            guard power.day(offset: 0) != nil else {
                size = CGSize(width: 560, height: power.hasTomorrow ? 190 : 112)
                break
            }
            // A line for a meeting without power, one for changed hours.
            if PowerPane.clash(power, calendar, at: power.now) != nil { size.height += 46 }
            if !power.previous.isEmpty { size.height += 22 * CGFloat(min(power.previous.count, 2)) }
        case .countdown:
            if isPickingDate { size.height = 304 }
        default:
            break
        }
        return CGSize(width: size.width, height: header + size.height + NotchGeometry.bodyBottomPadding)
    }

    /// The settings window is up: the panel stays open above it, so a colour
    /// is seen where it will be used.
    @Published var isShowingSettings = false
    /// Asks every panel to close — before the stage or a full-screen page
    /// comes up, and while the folded notch is what is being set.
    let foldRequests = PassthroughSubject<Void, Never>()

    func fold() { foldRequests.send() }

    // MARK: - Home page

    /// Tiles being moved around. Ends with the panel.
    @Published var isEditingHome = false
    /// The countdown tab has its calendar out, which needs more room.
    @Published var isPickingDate = false

    var homeTiles: [HomeTile] {
        var seen = Set<HomeTile>()
        return ConfigStore.shared.homeTiles.compactMap(HomeTile.init(rawValue:)).filter { seen.insert($0).inserted }
    }

    func span(of tile: HomeTile) -> HomeTile.Span {
        let index = ConfigStore.shared.homeSizes[tile.rawValue] ?? 0
        return tile.spans[min(max(index, 0), tile.spans.count - 1)]
    }

    var homeSpans: [HomeTile.Span] { homeTiles.map(span(of:)) }

    func isOnHome(_ tile: HomeTile) -> Bool { homeTiles.contains(tile) }

    func setOnHome(_ tile: HomeTile, _ on: Bool) {
        var list = homeTiles.filter { $0 != tile }
        if on { list.append(tile) }
        ConfigStore.shared.homeTiles = list.map(\.rawValue)
        updateTileServices()
        objectWillChange.send()
    }

    /// Puts `tile` where `anchor` stands.
    func moveHomeTile(_ tile: HomeTile, to anchor: HomeTile) {
        var list = homeTiles
        guard tile != anchor, let from = list.firstIndex(of: tile), let to = list.firstIndex(of: anchor) else { return }
        list.remove(at: from)
        list.insert(tile, at: min(to, list.count))
        ConfigStore.shared.homeTiles = list.map(\.rawValue)
        objectWillChange.send()
    }

    func cycleSize(_ tile: HomeTile) {
        let index = ConfigStore.shared.homeSizes[tile.rawValue] ?? 0
        ConfigStore.shared.homeSizes[tile.rawValue] = (index + 1) % tile.spans.count
        objectWillChange.send()
    }

    /// What every screen's panel adds up to, kept by `NotchController`: this
    /// model is shared by all of them and has no panel of its own. Plain
    /// properties, because nothing on screen reads them — a view asks its own
    /// `PanelState` about its own display.
    private(set) var isPanelActive = false
    var isTyping = false

    // MARK: - Which tabs are on the rail

    /// Tabs switched off in Settings. The rail is for what gets a glance
    /// between other things, and a mode used once a month may live there only
    /// if the people who never use it can take it off (#43). Off means two
    /// things, and the second is what makes the switch worth having: the icon
    /// leaves the rail, and the tab's background work stops with it — the
    /// clipboard poll, the calendar watch, the Now Playing helper. A hidden
    /// tab costs nothing, or it is not hidden.
    ///
    /// Kept as the set of what is off rather than what is on, so a tab added
    /// in a later version shows up for everyone instead of arriving hidden.
    /// Persisted in `config.json` (#67), alongside the rest of what makes
    /// sense on another Mac.
    @Published private(set) var hiddenTabs: Set<Tab> = NotchViewModel.loadHiddenTabs()

    private static func loadHiddenTabs() -> Set<Tab> {
        let raw = ConfigStore.shared.hiddenTabs
        return Set(raw.compactMap(Tab.init(rawValue:))).filter(\.canHide)
    }

    func isVisible(_ tab: Tab) -> Bool { !hiddenTabs.contains(tab) }

    /// The dock as arranged in Settings — hidden tabs included, so switching
    /// one back on puts it back where it was.
    @Published private(set) var tabOrder: [Tab] = NotchViewModel.loadTabOrder()

    /// The saved order, with whatever it does not mention — a tab added in a
    /// later version — put after the tab it follows by default, and anything
    /// it mentions twice or no longer knows dropped.
    private static func loadTabOrder() -> [Tab] {
        let config = ConfigStore.shared
        // Two rails are from before the dock. What sat on which side says
        // nothing about a single row, so that arrangement is let go.
        guard config.railRight.isEmpty else { return Tab.allCases }
        var seen = Set<Tab>()
        var order = config.railLeft
            .compactMap(Tab.init(rawValue:))
            .filter { seen.insert($0).inserted }
        guard !order.isEmpty else { return Tab.allCases }
        var previous: Tab?
        for tab in Tab.allCases {
            if !seen.contains(tab) {
                let index = previous.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
                order.insert(tab, at: index)
            }
            previous = tab
        }
        return order
    }

    /// Puts `tab` before `anchor`, or at the end.
    func moveTab(_ tab: Tab, before anchor: Tab?) {
        guard tab != anchor else { return }
        var order = tabOrder.filter { $0 != tab }
        order.insert(tab, at: anchor.flatMap { order.firstIndex(of: $0) } ?? order.count)
        guard order != tabOrder else { return }
        tabOrder = order
        ConfigStore.shared.railLeft = order.map(\.rawValue)
        ConfigStore.shared.railRight = []
    }

    func resetTabOrder() {
        tabOrder = Tab.allCases
        ConfigStore.shared.railLeft = []
        ConfigStore.shared.railRight = []
    }

    /// The dock as it stands with the switches applied.
    var dockTabs: [Tab] { tabOrder.filter(isVisible) }

    /// What ⌥1…⌥9, ⌥0 reach: the first ten on the dock.
    var numberedTabs: [Tab] { Array(dockTabs.prefix(10)) }

    /// "1"…"9", "0" for a tab that has a number.
    func hotkeyNumber(of tab: Tab) -> String? {
        guard let index = numberedTabs.firstIndex(of: tab) else { return nil }
        return index == 9 ? "0" : String(index + 1)
    }

    /// Where to land when the tab on screen is the one being taken away.
    private var firstVisibleTab: Tab { dockTabs.first ?? .home }

    func setVisible(_ target: Tab, _ visible: Bool) {
        guard target.canHide, isVisible(target) != visible else { return }
        if visible {
            hiddenTabs.remove(target)
            if started { startBackground(of: target) }
        } else {
            hiddenTabs.insert(target)
            stopBackground(of: target)
            // Done before the icon goes, so the pane never shows a tab the rail
            // no longer has — and `tab`'s own didSet handles what leaving it
            // means, the teleprompter's suspend included.
            if tab == target { tab = firstVisibleTab }
        }
        ConfigStore.shared.hiddenTabs = hiddenTabs.map(\.rawValue).sorted()
    }

    /// What a tab keeps running while nobody is looking at it. Only a few have
    /// anything: the rest are a file read on the way in, or a field. Currency
    /// is one of them — its timer must not keep asking the network after the
    /// icon has left the rail.
    private func startBackground(of target: Tab) {
        switch target {
        case .media:
            media.start()
            if isPanelActive { media.setActive(true) }
        case .clipboard:
            clipboard.start()
        case .calendar:
            // Only picks up where it left off if access was granted earlier;
            // it never prompts on its own.
            calendar.start()
            if isPanelActive { calendar.setActive(true) }
        case .shelf:
            // Off until the user grants a folder through `requestAccess`;
            // this only re-arms a watch already approved on a previous launch.
            screenshotFolder.resumeIfEnabled()
        case .currency:
            currencies.start()
        case .power:
            power.start()
        case .mail:
            mail.start()
        case .agent:
            agent.start()
            chats.start()
        case .home, .snippets, .translate, .notes, .teleprompter, .tools, .tasks, .countdown, .typewriter, .activity:
            break
        }
    }

    private func stopBackground(of target: Tab) {
        switch target {
        case .media: media.stop()
        case .clipboard: clipboard.stop()
        case .calendar: calendar.stop()
        case .shelf: screenshotFolder.stop()
        case .currency: currencies.stop()
        case .power: power.stop()
        case .mail: mail.stop()
        // Taking the tab off the rail with the screen still covered would
        // leave the tap installed and no way back to it.
        case .tools: keyboardLock.unlock()
        case .agent:
            agent.stop()
            chats.stop()
        case .home, .snippets, .translate, .notes, .teleprompter, .tasks, .countdown, .typewriter, .activity: break
        }
    }

    /// Whether any screen shows more than the bare notch. The stores whose
    /// clocks exist only for an open panel — the position ticker, the meeting
    /// countdown — follow this, and only for the tabs that are on the rail.
    func setPanelActive(_ active: Bool) {
        guard active != isPanelActive else { return }
        isPanelActive = active
        if isVisible(.media) { media.setActive(active) }
        if isVisible(.calendar) { calendar.setActive(active) }
        sound.setActive(active)
        if !active { isEditingHome = false }
        updateTileServices()
        loadLyrics()
    }

    /// Prices and the weather are asked for only while something shows them:
    /// the panel, or the folded notch set to them.
    private func updateTileServices() {
        let config = ConfigStore.shared
        let wantsPrices = (isPanelActive && (tab == .currency || isOnHome(.finance)))
            || Standby.shows(.finance)
        if wantsPrices { finance.start() } else { finance.stop() }
        let wantsWeather = (isPanelActive && isOnHome(.weather)) || Standby.shows(.weather)
        if wantsWeather { weather.start() } else { weather.stop() }
        system.setGlance(
            Standby.shows(.cpu, .memory, .battery, .network) && config.liveActivity
        )
    }

    /// Lyrics follow the track while the Music tab or the stage can show them.
    func loadLyrics() {
        guard let track = media.track else {
            lyrics.clear()
            return
        }
        let wanted = stage.isShown || (isPanelActive && tab == .media && ConfigStore.shared.showLyrics)
        guard wanted else { return }
        lyrics.load(
            title: track.title, artist: track.artist, album: track.album, duration: media.duration, key: track.key
        )
    }

    private var started = false

    /// Whether a click into the panel should hand it the keyboard. The tabs
    /// that type always do. The teleprompter does only while it has nothing to
    /// read: an empty script is shown as an editor, and an editor a click
    /// cannot put a caret into is the field from #53 all over again — the
    /// hover request on arrival is one chance, and a click has to be the
    /// second. With a script in it the tab is read, not written, and a click
    /// on play must not dim the caret of the window underneath.
    var clickTakesKeyboard: Bool {
        tab.needsKeyboard || (tab == .teleprompter && teleprompter.script.isEmpty)
    }

    @Published var tab: Tab = .home {
        didSet {
            // Opening the tab only re-checks the status. The permission prompt
            // is the user's own press on the button inside the pane: this is
            // the one permission Krylo asks for at all, and it deserves an
            // explanation before the system dialog, not after.
            if tab == .calendar { calendar.refreshAccess() }
            // The snippets file is edited from outside the app, so it is read
            // on the way in rather than held from launch.
            if tab == .snippets { snippets.reload() }
            // Same reason, sharper stakes: the shelf can hold files inside the
            // folders macOS guards, and looking at one raises a permission
            // prompt. It is asked here, with the shelf on screen, rather than
            // at launch with nothing to explain it.
            if tab == .shelf { shelf.refreshFromDisk() }
            // Rates update on a timer already; opening the tab asks once more
            // so a stale cache from the last few hours does not sit there.
            if tab == .currency {
                currencies.refreshIfNeeded()
                finance.refreshIfStale()
            }
            if tab != .home { isEditingHome = false }
            if tab != .countdown { isPickingDate = false }
            updateTileServices()
            loadLyrics()
            // Leaving the notes sweeps out the blank ones — they cost one
            // hover to recreate, and a trail of empty cards is the clutter a
            // scratchpad exists to avoid.
            if oldValue == .notes, tab != .notes { notes.leave() }
            // Leaving the tab that types gives the keyboard straight back —
            // done per screen, where the claim lives, in `NotchScreenPanel`.

            // Leaving the teleprompter stops the scroll and drops the pin, so
            // the panel goes back to obeying the pointer like everything else.
            if oldValue == .teleprompter, tab != .teleprompter { teleprompter.suspend() }
        }
    }

    /// Whether the panel must stay open with no pointer on it.
    ///
    /// This is the one exception to the rule stated at `NotchController.setOpen`
    /// — the pointer decides, always — and it exists because the teleprompter
    /// cannot work under that rule: the whole point is reading while looking at
    /// the camera, hands nowhere near the trackpad. The exception is kept as
    /// narrow as it can be. It applies to one tab, only while the script is
    /// actually moving, and it ends three ways that need no explaining: the
    /// script runs out, Escape, or a click anywhere outside the panel.
    var holdsOpen: Bool { tab == .teleprompter && teleprompter.isRunning }

    let media: MediaController
    let shelf: ShelfStore
    let clipboard: ClipboardStore
    let screenshotFolder: ScreenshotFolderWatcher
    let calendar: CalendarStore
    let translator: Translator
    let currencies: CurrencyStore
    let snippets: SnippetStore
    let notes: NoteStore
    let teleprompter: TeleprompterStore
    /// Shared by every pane that shows something worth not showing.
    let privacy = PrivacyMode()
    /// Here rather than in the controller, which now rebuilds a window per
    /// display: the lock is a system-wide mode and must outlive plugging a
    /// monitor in mid-wipe. The model is what survives a reconfiguration.
    let keyboardLock = KeyboardLock()
    /// Same reasoning as the lock: a countdown must outlive a monitor being
    /// plugged in, so it lives here and not in a window.
    let timers = TimerStore()
    let system = SystemMonitor()
    let tools = ScreenTools()
    let power = PowerStore()
    let mail = MailStore()
    let lyrics = LyricsStore()
    let tasks = TaskStore()
    let countdowns = CountdownStore()
    let finance = FinanceStore()
    let weather = WeatherStore()
    let sound = SoundControl()
    let actions = QuickActions()
    let shell = ShellStore()
    let events = NotchEvents()
    let agent = AgentBridge()
    let chats = ClaudeChats()
    let typewriter = TypewriterStore()
    let tray: TrayFlow
    let stage = StageController()

    private var cancellables = Set<AnyCancellable>()

    init() {
        self.media = MediaController()
        let shelf = ShelfStore()
        self.shelf = shelf
        self.tray = TrayFlow(shelf: shelf)
        self.clipboard = ClipboardStore()
        self.screenshotFolder = ScreenshotFolderWatcher()
        self.calendar = CalendarStore()
        self.translator = Translator()
        self.currencies = CurrencyStore()
        self.snippets = SnippetStore()
        self.notes = NoteStore()
        self.teleprompter = TeleprompterStore()

        // The panel header reads through to the stores — counters, the source
        // name, the equalizer. Nested ObservableObjects do not propagate on
        // their own, so those would only refresh when something else happened
        // to redraw the view.
        //
        // Forwarded only while the panel is open. Collapsed, there is nothing
        // these redraws could change — the panel is a black shape — yet the
        // stores keep their own schedule: a track change every few minutes, a
        // copy whenever one happens, and each send re-evaluated the whole
        // view for nobody. Opening repaints from the stores directly, because
        // `isOpen` is itself @Published and its own send does that.
        //
        // The stores with a text field in their pane — the translator, the
        // currency converter, the snippets and the notes — are deliberately
        // absent. They change on every keystroke, and redrawing the whole
        // panel per letter costs more than a stale counter: it rebuilds the
        // field, which drops the focus, so the first letter typed is also the
        // last one that lands. Their panes observe them directly, and the
        // header counter refreshes anyway, because the list is only ever
        // re-read on the way into the tab.
        for child in [
            media.objectWillChange,
            shelf.objectWillChange,
            clipboard.objectWillChange,
            calendar.objectWillChange,
        ] {
            child
                .sink { [weak self] _ in
                    guard let self, self.isPanelActive else { return }
                    self.objectWillChange.send()
                }
                .store(in: &cancellables)
        }
    }

    /// Off switch for people who copy images all day and do not want them
    /// kept. Persisted in `config.json` (#67) — see
    /// `ConfigStore.saveClipboardImages` for the default.
    static var saveClipboardImagesEnabled: Bool {
        get { ConfigStore.shared.saveClipboardImages }
        set { ConfigStore.shared.saveClipboardImages = newValue }
    }

    func start() {
        shelf.load()
        snippets.reload()
        events.start()
        stage.vm = self
        updateTileServices()

        // A question from Claude Code is the one thing that turns the panel
        // to its tab by itself — unless something is being typed.
        agent.onRequest = { [weak self] in
            guard let self, !isTyping, isVisible(.agent) else { return }
            tab = .agent
        }
        chats.onNews = { [weak self] news in
            guard let self, ConfigStore.shared.eventChats else { return }
            events.show(chats.event(for: news), for: 6)
        }
        chats.onLow = { [weak self] limits, kind in
            guard let self, ConfigStore.shared.eventLimits else { return }
            events.show(ClaudeChats.event(for: limits, kind), for: 6)
        }
        media.$track
            .map { $0?.key }
            .removeDuplicates()
            .sink { [weak self] _ in
                // A pass later: the store sets the track before the length.
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.loadLyrics() }
                }
            }
            .store(in: &cancellables)
        ConfigStore.shared.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.updateTileServices()
                        self?.loadLyrics()
                    }
                }
            }
            .store(in: &cancellables)

        // Screenshots reach the shelf through here whether they were taken on
        // this Mac or on a phone: a copy made on the phone arrives in the same
        // pasteboard, carried over by Continuity.
        //
        // The switch is asked by the store before it touches image data, not
        // here after the fact: turned off, a copied picture used to be encoded
        // to PNG in full just to be dropped on this doorstep — pure heat on
        // exactly the machines whose owners turned the feature off.
        clipboard.wantsImages = { Self.saveClipboardImagesEnabled }
        clipboard.onImage = { [weak self] png in
            guard let self, let url = ScreenshotVault.save(png) else { return }
            self.receivedScreenshot(at: url)
        }

        // Same destination as a clipboard screenshot, and the same reason:
        // confirmation that the shot actually landed.
        screenshotFolder.onImage = { [weak self] url in
            guard let self else { return }
            self.receivedScreenshot(at: url)
        }

        // The background of every tab that is on the rail, and of no other.
        started = true
        for target in Tab.allCases where isVisible(target) { startBackground(of: target) }
        // The default tab may have been switched off in a previous session.
        if !isVisible(tab) { tab = firstVisibleTab }
    }

    func stop() {
        started = false
        for target in Tab.allCases { stopBackground(of: target) }
        // Whatever was typed makes it to disk even when quitting mid-thought.
        notes.flush()
        tasks.flush()
        countdowns.flush()
        typewriter.flush()
        ConfigStore.shared.flush()
    }

    /// A screenshot that arrived on its own — copied elsewhere, or synced
    /// from a phone by Continuity — rather than one the user handed to the
    /// panel directly. It goes on the shelf either way, but only switches to
    /// showing it when nobody is mid-sentence: the tab's own field would
    /// slide out from under the caret, and losing the keyboard mid-word sends
    /// the rest of the sentence to whatever is underneath. The shelf's
    /// counter already shows the new picture, so nothing about it is lost by
    /// waiting.
    ///
    /// With the shelf switched off the file is still kept — the folder it was
    /// saved to is the user's, and the card will be there when the shelf is
    /// back — but the panel does not jump to a tab that is not on the rail.
    func receivedScreenshot(at url: URL) {
        shelf.add([url])
        guard !isTyping, isVisible(.shelf) else { return }
        tab = .shelf
    }

    /// A file the user dropped on the panel by hand — switching to the shelf
    /// is the point, not a side effect to guard against. Refused when the
    /// shelf is off: a drop that lands nowhere visible is worse than one that
    /// bounces.
    func accept(urls: [URL], zone: Int = 0) -> Bool {
        guard isVisible(.shelf) else { return false }
        tab = .shelf
        switch zone {
        case 1:
            tray.airDrop(urls)
        case 2:
            if let url = urls.first { tray.askFormat(url) }
            if urls.count > 1 { shelf.add(Array(urls.dropFirst())) }
        default:
            tray.keep(urls)
        }
        return true
    }
}
