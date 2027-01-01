import SwiftUI

struct CalendarPane: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var privacy: PrivacyMode
    /// Only the account names under the gear type; the agenda never does.
    @Binding var wantsKeyboard: Bool

    @FocusState private var focusedAccount: String?
    @Environment(\.krAccent) private var accent
    /// Names being typed, committed on Return, on leaving the field and on
    /// Done — not per keystroke: each commit reloads the store, and a reload
    /// under a field mid-word would take the caret with it.
    @State private var aliasDrafts: [String: String] = [:]

    /// One cover for the whole tab rather than one per meeting: the agenda is a
    /// dense list of short rows, and a column of eyes in it would be louder
    /// than the meetings. Times stay legible either way — a time says nothing
    /// on its own, and the countdown in the panel's header shows one anyway.
    private var hidden: Bool { privacy.hides(.calendar, "calendar") }

    /// Which calendars feed the panel, apart from which ones Calendar.app
    /// shows (#36). A button rather than a menu: toggling several calendars
    /// in a row through a menu means reopening it after every click, since a
    /// menu closes on the click that answers it — a view in the tab itself
    /// does not have that problem.
    @State private var showingCalendars = false
    /// Spins the refresh arrow once per press, so the press visibly landed
    /// even when nothing on screen changes.
    @State private var refreshTurns = 0.0
    /// The account row a dragged account would land above, or "end".
    @State private var accountDropTarget: String?
    /// The account whose name is being typed; the others show as text.
    @State private var editingAccount: String?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                switch calendar.access {
                case .notRequested:
                    permissionPrompt
                case .denied:
                    deniedState
                case .granted:
                    if showingCalendars {
                        calendarsList
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            // Only worth a row when there is a choice to make.
                            if calendar.accounts.count > 1 {
                                accountBar
                            }
                            CalendarBoard(calendar: calendar, hidden: hidden)
                        }
                    }
                }
            }
            if calendar.access == .granted {
                HStack(spacing: 2) {
                    if !showingCalendars { refreshButton }
                    calendarsToggle
                }
            }
        }
    }

    private var refreshButton: some View {
        Button {
            calendar.refreshAll()
            withAnimation(.easeInOut(duration: 0.6)) { refreshTurns += 1 }
        } label: {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 13))
                .foregroundStyle(Theme.tertiary)
                .rotationEffect(.degrees(refreshTurns * 360))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(localized("Refresh Calendars"))
    }

    /// A gear while browsing the agenda; a filled "Done" pill while the list
    /// is open, so leaving it reads as finishing a choice rather than as
    /// dismissing a popup — even though every tap already applied on its own.
    private var calendarsToggle: some View {
        Button {
            if showingCalendars {
                commitAliases()
                focusedAccount = nil
                wantsKeyboard = false
            }
            showingCalendars.toggle()
        } label: {
            if showingCalendars {
                Text(localized("Done"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.surfaceHover))
            } else {
                Image(systemName: "gearshape")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 22, height: 22)
            }
        }
        .buttonStyle(.plain)
        .help(localized(showingCalendars ? "Done" : "Calendars"))
    }

    /// A checkbox per calendar EventKit knows about, defaulting to whatever
    /// Calendar.app currently shows — a pick made here overrides that
    /// permanently, in either direction, and holds regardless of what the
    /// checkbox in Calendar.app does afterwards. Each tap reloads the agenda
    /// at once, there is nothing here to save.
    private var calendarsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localized("Calendars"))
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .padding(.trailing, 60)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !calendar.accounts.isEmpty {
                        accountNames
                    }
                    ForEach(calendar.calendarOptions) { option in
                        Button {
                            calendar.setCalendarShown(!option.isShown, identifier: option.id)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: option.isShown ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 14))
                                    .foregroundStyle(option.isShown ? .white : Theme.tertiary)
                                Text(option.title)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Theme.secondary)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.trailing, 60)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.top, 4)
    }

    // MARK: - Accounts

    /// A name per account: click it to type a new one, which replaces the
    /// name on its chip. Drag a row up or down; the chips above the agenda
    /// follow that order.
    private var accountNames: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localized("Accounts").uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(Theme.tertiary)
            ForEach(calendar.accounts) { account in
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 18, height: 24)
                    if editingAccount == account.id {
                        TextField(
                            account.systemTitle,
                            text: Binding(
                                get: { aliasDrafts[account.id] ?? calendar.alias(for: account.id) },
                                set: { aliasDrafts[account.id] = $0 }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .foregroundStyle(.white)
                        .focused($focusedAccount, equals: account.id)
                        .onSubmit {
                            commitAlias(account.id)
                            editingAccount = nil
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.surfaceHover)
                        )
                    } else {
                        // A name, not a field, until clicked: an editable
                        // field takes any text dropped on it, and the account
                        // being dragged is carried as text — it would land in
                        // the field as its identifier instead of moving.
                        let alias = calendar.alias(for: account.id)
                        Text(verbatim: alias.isEmpty ? account.systemTitle : alias)
                            .font(.system(size: 13.5))
                            .foregroundStyle(alias.isEmpty ? Theme.tertiary : Color.white)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Theme.surface)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingAccount = account.id
                                wantsKeyboard = true
                                // The field exists only from the next pass.
                                DispatchQueue.main.async { focusedAccount = account.id }
                            }
                    }
                }
                .contentShape(Rectangle())
                .draggable(account.id) {
                    Text(verbatim: account.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.8)))
                        .foregroundStyle(.white)
                }
                .help(localized("Drag to reorder"))
                .overlay(alignment: .top) { if accountDropTarget == account.id { dropGap } }
                .dropDestination(for: String.self) { items, _ in
                    dropAccount(items, before: account.id)
                } isTargeted: { hovering in
                    hoverAccount(account.id, hovering)
                }
            }
            // The end of the list, to drop an account last.
            Color.clear
                .frame(height: 10)
                .contentShape(Rectangle())
                .overlay(alignment: .top) { if accountDropTarget == "end" { dropGap } }
                .dropDestination(for: String.self) { items, _ in
                    dropAccount(items, before: nil)
                } isTargeted: { hovering in
                    hoverAccount("end", hovering)
                }
            Text(localized("Leave empty to use the name from macOS"))
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.tertiary)
                .padding(.bottom, 4)
        }
        .padding(.trailing, 60)
        .onChange(of: focusedAccount) { previous, current in
            if let previous { commitAlias(previous) }
            if current == nil { editingAccount = nil }
        }
        .onChange(of: wantsKeyboard) { _, wants in
            if !wants {
                focusedAccount = nil
                editingAccount = nil
            }
        }
    }

    private var dropGap: some View {
        Capsule()
            .fill(Color.accentColor)
            .frame(height: 2)
            .offset(y: -4)
            .allowsHitTesting(false)
    }

    private func hoverAccount(_ id: String, _ hovering: Bool) {
        if hovering {
            accountDropTarget = id
        } else if accountDropTarget == id {
            accountDropTarget = nil
        }
    }

    private func dropAccount(_ items: [String], before anchor: String?) -> Bool {
        accountDropTarget = nil
        guard let id = items.first, calendar.accounts.contains(where: { $0.id == id }) else { return false }
        withAnimation(Theme.contentAnimation) {
            calendar.moveAccount(id, before: anchor)
        }
        return true
    }

    private func commitAlias(_ id: String) {
        guard let draft = aliasDrafts[id] else { return }
        calendar.setAlias(draft, for: id)
        aliasDrafts[id] = nil
    }

    private func commitAliases() {
        for id in aliasDrafts.keys { commitAlias(id) }
    }

    /// "All", then one chip per account. Narrowing here narrows everything the
    /// tab shows, the countdown in the header included.
    private var accountBar: some View {
        HStack(spacing: 4) {
            accountChip(id: nil, title: localized("All Accounts"), help: nil)
            ForEach(calendar.accounts) { account in
                accountChip(id: account.id, title: account.shortTitle, help: account.title)
            }
        }
        // Clear of the refresh arrow and the gear in the top-trailing corner.
        .padding(.trailing, 54)
    }

    private func accountChip(id: String?, title: String, help: String?) -> some View {
        let selected = calendar.accountFilter == id
        return Button {
            calendar.accountFilter = id
        } label: {
            Text(verbatim: title)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(selected ? accent : Look.text2)
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(Capsule().fill(selected ? accent.opacity(0.2) : Look.tile))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help ?? title)
    }

    /// "Через 12 мин" / "Идёт сейчас" — shown in the panel header, on its own,
    /// so it is a label and starts with a capital in either language.
    static func countdown(to meeting: CalendarStore.Meeting, from now: Date) -> String {
        phrase(to: meeting, from: now).sentenceCased
    }

    /// The wording alone, lower-case as the languages have it. Kept apart from
    /// the capital so the same phrases could stand mid-sentence one day.
    private static func phrase(to meeting: CalendarStore.Meeting, from now: Date) -> String {
        if meeting.isRunning { return localized("now") }
        let minutes = Int((meeting.start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return localized("any moment") }
        if minutes < 60 { return localized("in %d min", minutes) }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return rest == 0 ? localized("in %d h", hours) : localized("in %d h %d min", hours, rest)
        }
        let days = hours / 24
        return days == 1 ? localized("tomorrow") : localized("in %d d", days)
    }

    // MARK: - States

    private var permissionPrompt: some View {
        VStack(spacing: 9) {
            Image(systemName: "calendar")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text("See your next meetings")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Theme.secondary)
            Text("Krylo needs access to Calendar to show what is next.\nIt is asked for only here.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiary)
                .multilineTextAlignment(.center)
            // Padding and background belong inside the label: with .plain the
            // hit area is the label itself, so decorating the Button from the
            // outside leaves a capsule that only responds on its lettering.
            // "Continue", not "Allow": the granting happens in the system
            // dialog that follows, and App Review reads our own button saying
            // "Allow" as the app pressing for a yes before macOS has asked.
            Button {
                calendar.requestAccess()
            } label: {
                Text("Continue")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.surfaceHover))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var deniedState: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text("Calendar access is off")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Theme.secondary)
            Text("Settings → Privacy → Calendars")
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text("No more meetings")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Theme.secondary)
            Text("Nothing on the calendar for the next day")
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A list row that visibly takes the press, so a click that landed is seen
/// to have landed.
private struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.12 : 0))
            )
    }
}
