# Krylo

*English · [Русский](README.ru.md)*

The MacBook notch as a working tool. A native SwiftUI/AppKit app: invisible at
rest, it unfolds on hover into a panel with a player, a file shelf, the
clipboard, the calendar, a timer and small tools. While music plays, the
folded notch widens to show the cover and an equalizer.

![The Krylo panel](docs/panel.png)

```
0 % CPU at rest  ·  ≈40 MB + 14 MB helper  ·  no analytics, no auto-update
```

## What it does

| Tab | What it does |
|---|---|
| **Home** | A page of tiles you arrange yourself: player, focus and break timer, volume, brightness, the next meeting, weather, quick actions, apps, power cuts, load, countdown, tasks, note, a quote, a mirror. The grid button in the panel's top right corner turns on rearranging: drag, resize, remove, add |
| **Music** | Artwork, track, a scrubber that seeks, prev / play-pause / next, and time-synced lyrics (a click on a line goes to it). **Stage** puts the lyrics on the whole screen in four styles. The source is **anything** macOS itself can see: a player, a browser tab, any app |
| **Tray** | Drag files to the notch and let go over one of three targets: keep, AirDrop or convert (pictures, PDF, video, sound; on the Mac itself). Files kept there stay until needed; drag a card out and the file goes wherever it is dropped. A copied link can be downloaded straight onto the shelf. A screenshot taken to the clipboard lands here too |
| **Clipboard** | The last 40 copies, in memory only; a click puts one back. Pin an entry to keep it on top and across restarts (pins alone are saved, to `clipboard-pins.json`). Password managers' entries are never kept |
| **Snippets** | Your own list of things you are tired of typing. A click copies one. Kept in `snippets.json`, editable by hand |
| **Calendar** | The next meeting with a countdown and a join button (Meet, Zoom, Teams and others). On the right, the whole of today (past ones dimmed, the current one marked) and the week ahead, by day. An account switcher (every Google account, iCloud, …) with names of your own, a calendar picker and a refresh button |
| **Mail** | The Inbox of Apple Mail: the last three days and anything still unread, newest first, in two columns; unread count, account chips, Recent / Unread. A click opens the message in Mail. Read through Mail's scripting (macOS asks once); no passwords or tokens in Krylo. Accounts are turned on under System Settings → Internet Accounts → Mail |
| **Power** | Scheduled power cuts for your Prykarpattyaoblenergo queue (2.2 by default): a ring counting down to the next switch (green to the cut, red to the return), today as a timeline with hours, the past dimmed and the next cut picked out, tomorrow in a line under it. A changed schedule is flagged with what it was before. Optional macOS notification before each cut, and at once when the schedule changes at the last minute (a cut added minutes before it starts, one under way extended). Refreshed every 5 minutes |
| **Translate** | Type on the left, the translation appears on the right — offline, using macOS. Russian, Ukrainian and English: the source is told by its letters, the target is a click on the right column's header |
| **Tasks** | Today, this week, finished; each with a colour |
| **Countdown** | Days and hours until something. The pinned one shows in the folded notch |
| **Finance** | Shares, crypto, metals and currencies with the day's line; a currency converter |
| **Notes** | Quick notes with a bit of Apple Notes: title / heading / body / mono, bold, italic, underline, strikethrough, checklists you tick with a click, bullet and numbered lists that continue on Return, links that open on a click. Each note can have a colour, a status (idea, in progress, important, done) and a pin; done ones sink to the bottom. Blank ones sweep themselves out |
| **Typewriter** | Paper, ink, key clicks and a bell; also on the whole screen |
| **Teleprompter** | A script scrolling under the camera at the speed you set, so the recording looks into the lens. One-button clear |
| **Tools** | Load (CPU, memory, network, battery, the heaviest processes), timer and stopwatch, a one-command terminal, apps, a mirror, and screen tools: keyboard lock for wiping, **text from screen**, **colour picker**, **QR from the clipboard** |
| **Activity** | What the folded notch shows first when several things are going on |
| **AI** | Claude chats from the browser: which are at work and which have answered, over several Chrome profiles, a press opens the chat in its own profile; the limits left in a profile of your choice ([how to connect](#claude-chats)). For Claude Code in the terminal: what it is doing, and its permission questions answered from the notch. Connected by a button: it adds a hook to `~/.claude/settings.json` and keeps the old file beside it. Nothing is ever approved without a press |

**The folded notch.** While music plays the notch widens: on the left the
cover or a dancing penguin, on the right an
equalizer in the cover's colour. Around it, a pulsing glow — the cover's
colour, a rainbow or a random one, with its own speed and strength. A running
timer or stopwatch takes the wings instead of the music. Ten minutes (or 5, 15,
30) before a scheduled power cut, an orange bolt and the time it goes take
them over everything. With nothing going on, a standby display of your
choice: date and time, weather, the next meeting, tasks, load, battery, power
cuts or a quote. Headphones connecting, the charger and browser downloads show
for a few seconds under the notch. It is drawing only: clicks on
menu bar items next to the notch go through as usual.

**Appearance.** Accent colour (or the album cover's), a notch or a floating
island, a background — black, the cover's colours, gradients or a photo of
your own, with blur and dimming — and the opacity of the tiles. Settings open
in their own window, with the panel above it as a live preview. Interface
language — Russian, Ukrainian, English, or as in the system.

Tabs live on a dock under the panel. Any of them can be switched off in
**Settings → Tabs**, and its background work stops with it; they are dragged
there to reorder.

**Keyboard.** ⌥Space opens and closes the panel from anywhere, ⌥1…⌥9, ⌥0 open
the tabs in rail order; Esc closes. Both are set in **Settings → Keyboard
Shortcuts** — through the system's hot keys, no Accessibility permission.

## Requirements

- macOS 15 or later
- Swift 6 (Command Line Tools are enough: `xcode-select --install`)

Macs without a notch work too: the app draws one at the centre of the top edge.

## Building

```bash
git clone https://github.com/wbsenderer/krylo.git
cd krylo
./Scripts/bundle.sh
mv build/Krylo.app /Applications/ && open /Applications/Krylo.app
```

Update and rebuild:

```bash
cd ~/krylo && git pull && pkill -x Krylo; ./Scripts/bundle.sh && rm -rf /Applications/Krylo.app && mv build/Krylo.app /Applications/ && open /Applications/Krylo.app
```

### A stable signature (once)

Without one, every build is signed afresh and macOS treats it as a new app:
Screen Recording, Accessibility and Calendar have to be granted again. A
personal code-signing certificate named `Krylo Local` fixes that —
`bundle.sh` finds it by itself and says `signing with the local certificate`.

In Keychain Access: Keychain Access menu → Certificate Assistant → Create a
Certificate… → name `Krylo Local`, Self Signed Root, Code Signing. Or in
Terminal:

```bash
cd /tmp && printf '[req]\ndistinguished_name=dn\nprompt=no\n[dn]\nCN=Krylo Local\n[ext]\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\nbasicConstraints=critical,CA:false\n' > krylo.cnf \
&& /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -keyout krylo.key -out krylo.crt -config krylo.cnf -extensions ext \
&& /usr/bin/openssl pkcs12 -export -inkey krylo.key -in krylo.crt -name "Krylo Local" -out krylo.p12 -passout pass:krylo \
&& security import krylo.p12 -k ~/Library/Keychains/login.keychain-db -P krylo -T /usr/bin/codesign; \
rm -f krylo.key krylo.crt krylo.p12 krylo.cnf
```

It is free and lasts ten years. `CSSMERR_TP_NOT_TRUSTED` next to it is
expected: the certificate is your own, not Apple's.

The app icon is `Resources/AppIcon.svg`; after editing it run
`./Scripts/make-icon.sh`.

## Claude chats

An extension in Chrome tells Krylo which claude.ai chats are at work and which
have answered. Once, AI tab → **Connect the Browser**, then in every Chrome
profile that has Claude:

1. Open `chrome://extensions` and turn on **Developer mode**.
2. Drag the folder `~/Library/Application Support/Krylo/Chrome Extension` onto
   that page (the **Show the Folder** button finds it).
3. Name the profile on the page that opens, and keep a claude.ai tab open.

**Limits.** The gear in the AI tab chooses one profile whose limits to watch:
what is left of the five hours and of the week, under the big orbit. About
every ten minutes the extension opens Claude's Usage over a claude.ai tab that
nobody is looking at, reads the two meters and closes it; no tab is opened for
it. Other profiles never do this.

**Switching it off.** The extension's button in Chrome has a switch for its
profile: off, it reads nothing and is not connected.

The extension reads the chat list in the sidebar: titles and the marks beside
them, never messages. They go to Krylo through Chrome's native messaging and a
socket only your user can open, nothing goes online. Krylo updates the
extension by itself. If Claude's site changes how it marks its chats, the
extension will have to follow.

## Giving it to someone else

```bash
ditto -c -k --keepParent /Applications/Krylo.app ~/Desktop/Krylo.zip
```

Send the archive any way you like. On the other Mac: unzip, drag to
Applications, open — macOS says it cannot verify the developer — then
**System Settings → Privacy & Security → Open Anyway**. Once only: the app is
not notarised by Apple (that needs a paid Developer ID). Fallback:
`xattr -dr com.apple.quarantine /Applications/Krylo.app`.

There is no auto-update. A new version is a new archive replacing the app in
Applications; settings, notes and permissions survive. The version number is
the first line of the menu bar menu and lives in `Scripts/version`.

Scripts for signed, notarised releases (`Scripts/dmg.sh`,
`Scripts/release.sh`, `docs/signing.md`) need a Developer ID certificate.

## Permissions

Each one only when its feature is used:

- **Calendar** — the Calendar tab, on a button press after an explanation.
- **Screen Recording** — text from screen.
- **Accessibility** — the keyboard lock.
- **Camera** — the mirror, on only after a press and only while on screen.
- **Files in Downloads, Documents, Desktop** — previews of such files on the shelf.

Until then the app runs with none.

## Network and data

Krylo goes online only for these:

- **Currency rates** — a public table of daily rates, while the tab is on.
- **Lyrics** — `lrclib.net`, by title and artist, while the Music tab with
  lyrics or the Stage is open.
- **Quotes** — Yahoo Finance, while something shows them. Not an official
  API: if it changes, the tab says prices are unavailable.
- **Weather** — `open-meteo.com`, for the city picked in Settings.
- **Spotify covers** — when the player itself did not provide one.
- **Power cut schedule** — `be-svitlo.oe.if.ua`, Prykarpattyaoblenergo's
  public schedule for the queue picked in Settings, every 5 minutes while
  the Power tab is on the rail. Only the queue number is sent.
- **QR codes of plain text** — the phone opens `wbsenderer.github.io/krylo`
  (the `gh-pages` branch). The text travels after `#` in the address, which
  browsers never send to the server, and the page wipes it from the address
  as soon as it opens.

No analytics, telemetry or auto-update.

Data stays local:

- `~/Library/Application Support/Krylo/` — `config.json` (settings),
  `snippets.json`, `notes.json`, your own icon;
- `~/Pictures/Krylo/` — clipboard screenshots. Never deleted automatically:
  Settings → Clear Screenshots Folder, or switch off saving them.

## How it works

Why the window is shaped the way it is, why the pointer is polled, why Now
Playing is read from inside `/usr/bin/perl`, what idling costs:
**[docs/architecture.md](docs/architecture.md)**.

## Limitations

- Now Playing rests on a private framework and on `/usr/bin/perl` being a
  platform binary without library validation. Apple may close that in any
  macOS update — the fallback through Music and Spotify then takes over. For
  the same reason the app cannot go to the App Store.
- The shelf points at files rather than copying them; a moved original drops
  off the shelf on the next launch. Clipboard screenshots are the exception,
  copied to `~/Pictures/Krylo`.
- The join button appears only if the call link is in the event itself.
- macOS does not always pass on a renamed calendar account — name it in Krylo
  instead, under the gear on the Calendar tab.
- The glow pulses at a set tempo, not to the actual sound: following the sound
  would mean recording system audio all the time.
- The GitHub Actions build runs on demand only. It also walks the app through
  every tab and photographs it (`App/Tour.swift`, compiled only for that job).

## Layout

```
Sources/Krylo
├── main.swift                    entry point
├── App/
│   ├── AppDelegate.swift         menu bar icon, launch at login
│   ├── MenuBarIcon.swift         feather, symbols or a picture of your own
│   ├── InterfaceLanguage.swift   language picked in Settings
│   ├── Migration.swift           small cleanups after an update
│   └── Strings.swift             string lookup, current language
├── Notch/                        the window over the notch, geometry, pointer, screens
├── Model/                        tabs, privacy mode
├── Home/, Stage/, Typewriter/, Settings/   the home page, the full-screen lyrics, and so on
├── Services/
│   ├── MediaController.swift, NowPlayingFeed.swift, PlayerBridge.swift
│   ├── ShelfStore.swift, ClipboardStore.swift, ScreenshotVault.swift
│   ├── SnippetStore.swift, NoteStore.swift, ConfigStore.swift
│   ├── CalendarStore.swift       meetings, accounts and their names
│   ├── TimerStore.swift          countdown and stopwatch
│   ├── SystemMonitor.swift       CPU, memory, network, battery, processes
│   ├── ScreenTools.swift         text from screen, colour picker, QR
│   └── Translator.swift, CurrencyStore.swift, TeleprompterStore.swift, …
└── UI/
    ├── NotchContentView.swift, the tab panes
    ├── PanelBackground.swift     panel background and cover colours
    ├── LiveActivity.swift        the widened notch and the glow
    └── NotchCompanion.swift      the penguin

Sources/KryloMediaHelper/helper.m dylib for /usr/bin/perl: MediaRemote → JSON
Sources/KryloClaudeRelay/relay.c  started by Chrome, carries chat states to Krylo
Extension/                        the Chrome extension itself
```

## Licence

MIT — see [LICENSE](LICENSE).
