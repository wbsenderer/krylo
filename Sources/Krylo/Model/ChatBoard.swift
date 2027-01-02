import Foundation

/// A Claude chat in one of the browser's profiles that is worth showing: at
/// work, waiting for a word, or answered and not read yet.
struct ClaudeChat: Identifiable, Equatable, Sendable {
    enum State: Int, Sendable { case asks, answered, working }

    let id: String
    let profile: String
    var path: String
    var title: String
    var state: State
    /// When it got into this state.
    var since: Date
    /// Claude's own page marks it as unread; the mark going away means read.
    var marked = false
    /// Seen turning into this state, rather than found in it: an old unread
    /// chat is listed, but is no news.
    var fresh = true
    /// How long the answer took, when its beginning was seen.
    var took: TimeInterval?
}

/// What one profile's extension says, as it comes off the wire.
struct ChatReport: Decodable, Sendable {
    struct Profile: Decodable, Sendable {
        let id: String
        let name: String
    }

    struct Chat: Decodable, Sendable {
        let id: String
        let path: String
        let title: String
        let state: String
    }

    let version: String
    let profile: Profile
    let tabs: Int
    let watched: String?
    let chats: [Chat]
    let quiet: [String]
    /// Only from the profile Krylo asked for them.
    var limits: Limits?
    /// Switched off in the extension itself.
    var off: Bool?

    /// In per cent used, and moments in seconds.
    struct Limits: Decodable, Sendable {
        struct Session: Decodable, Sendable {
            let used: Double
            let ends: Double?
        }

        struct Week: Decodable, Sendable {
            let used: Double
            let day: Int?
        }

        let session: Session?
        let week: Week?
        let at: Double
    }
}

/// Turns what the profiles report into what changed: who has just answered,
/// who waits. No clock and no connections of its own, so that it can be
/// tested.
struct ChatBoard {
    struct Profile: Identifiable, Equatable {
        let id: String
        var name: String
        var tabs: Int
        var watched: String?
        /// Set while the connection is lost.
        var goneSince: Date?
    }

    struct News: Equatable {
        let chat: ClaudeChat
        let profile: String
    }

    /// Between two steps of one answer the mark blinks off for a moment.
    static let blink: TimeInterval = 1.5
    /// How long a chat nobody reports any more is believed.
    static let unseenFor: TimeInterval = 120
    /// The browser restarting the extension, or Krylo being updated.
    static let goneFor: TimeInterval = 40

    private struct Key: Hashable {
        let profile: String
        let chat: String
    }

    private(set) var profiles: [Profile] = []
    private var chats: [Key: ClaudeChat] = [:]
    /// Said to be silent since.
    private var silent: [Key: Date] = [:]
    /// In neither list since.
    private var unseen: [Key: Date] = [:]

    /// Those waiting for a person first, the latest on top; then those at
    /// work, the longest at it on top.
    var list: [ClaudeChat] {
        chats.values.sorted { a, b in
            if (a.state == .working) != (b.state == .working) { return b.state == .working }
            if a.fresh != b.fresh { return a.fresh }
            if a.since != b.since { return a.state == .working ? a.since < b.since : a.since > b.since }
            return a.id < b.id
        }
    }

    func name(of profile: String) -> String { profiles.first { $0.id == profile }?.name ?? "" }

    // MARK: - Reports

    mutating func take(_ report: ChatReport, at now: Date) -> [News] {
        let fresh = Profile(
            id: report.profile.id, name: report.profile.name, tabs: report.tabs, watched: report.watched
        )
        if let index = profiles.firstIndex(where: { $0.id == fresh.id }) {
            profiles[index] = fresh
        } else {
            profiles.append(fresh)
        }

        var news: [News] = []
        var seen = Set<Key>()
        for item in report.chats {
            let key = Key(profile: fresh.id, chat: item.id)
            seen.insert(key)
            silent[key] = nil
            unseen[key] = nil
            let state: ClaudeChat.State = switch item.state {
            case "working": .working
            case "asks": .asks
            default: .answered
            }
            let before = chats[key]
            if state == .answered, item.id == fresh.watched {
                chats[key] = nil
                continue
            }
            var chat = before ?? ClaudeChat(
                id: item.id, profile: fresh.id, path: item.path, title: item.title, state: state, since: now
            )
            chat.path = item.path
            chat.title = item.title
            chat.marked = state == .answered
            if before == nil { chat.fresh = state != .answered }
            if chat.state != state {
                chat.fresh = true
                chat.took = chat.state == .working && state == .answered ? now.timeIntervalSince(chat.since) : nil
                chat.state = state
                chat.since = now
            }
            chats[key] = chat
            // An answer nobody saw being written is from before Krylo looked:
            // listed, not announced.
            let changed = before?.state != state
            if changed, state == .asks || (state == .answered && before != nil), item.id != fresh.watched {
                news.append(News(chat: chat, profile: fresh.name))
            }
        }

        let quiet = Set(report.quiet.map { Key(profile: fresh.id, chat: $0) })
        for (key, chat) in chats where key.profile == fresh.id && !seen.contains(key) {
            if report.tabs == 0 {
                forget(key)
            } else if quiet.contains(key) {
                unseen[key] = nil
                switch chat.state {
                case .working: silent[key] = silent[key] ?? now
                case .asks: forget(key)
                case .answered: if chat.marked || key.chat == fresh.watched { forget(key) }
                }
            } else if chat.state == .answered, key.chat == fresh.watched {
                forget(key)
            } else {
                silent[key] = nil
                unseen[key] = unseen[key] ?? now
            }
        }
        return news
    }

    mutating func lost(_ profile: String, at now: Date) {
        guard let index = profiles.firstIndex(where: { $0.id == profile }) else { return }
        profiles[index].goneSince = now
    }

    mutating func clear() { self = ChatBoard() }

    /// Gone on purpose, with nothing to wait for.
    mutating func remove(_ profile: String) {
        profiles.removeAll { $0.id == profile }
        for key in Array(chats.keys) where key.profile == profile { forget(key) }
    }

    /// Read here: pressed in the list.
    mutating func read(_ chat: ClaudeChat) {
        let key = Key(profile: chat.profile, chat: chat.id)
        if chats[key]?.state == .answered { forget(key) }
    }

    private mutating func forget(_ key: Key) {
        chats[key] = nil
        silent[key] = nil
        unseen[key] = nil
    }

    // MARK: - Time

    /// What has become true merely because time went by.
    mutating func settle(at now: Date) -> [News] {
        var news: [News] = []
        for (key, since) in silent where now.timeIntervalSince(since) >= Self.blink {
            silent[key] = nil
            guard var chat = chats[key] else { continue }
            let profile = profiles.first { $0.id == key.profile }
            if profile?.watched == key.chat {
                // Written before somebody's eyes.
                forget(key)
                continue
            }
            chat.took = since.timeIntervalSince(chat.since)
            chat.state = .answered
            chat.since = since
            chats[key] = chat
            news.append(News(chat: chat, profile: profile?.name ?? ""))
        }
        for (key, since) in unseen where now.timeIntervalSince(since) >= Self.unseenFor {
            // An answer waits to be read, seen or not.
            if chats[key]?.state == .answered { unseen[key] = nil } else { forget(key) }
        }
        for profile in profiles {
            guard let gone = profile.goneSince, now.timeIntervalSince(gone) >= Self.goneFor else { continue }
            remove(profile.id)
        }
        return news.sorted { $0.chat.since < $1.chat.since }
    }

    /// When `settle` is next worth calling.
    var due: Date? {
        let waiting = silent.values.map { $0.addingTimeInterval(Self.blink) }
            + unseen.values.map { $0.addingTimeInterval(Self.unseenFor) }
            + profiles.compactMap { $0.goneSince?.addingTimeInterval(Self.goneFor) }
        return waiting.min()
    }
}
