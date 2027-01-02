import Foundation

/// What is left of Claude's two limits in the watched profile, as its own
/// Usage page says it.
struct ClaudeLimits: Codable, Equatable {
    /// Per cent left of the five-hour one, and when it starts over.
    var session: Int?
    var sessionEnds: Date?
    /// Per cent left of the weekly one, and which of its seven days it is.
    var week: Int?
    var weekDay: Int?
    var at: Date
    var profile: String

    /// From here on it is time to be careful.
    static let low = 10

    /// Less than five hours ahead, so morning or evening goes without saying.
    static let clock = Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits)

    init(_ report: ChatReport.Limits, profile: String) {
        func left(_ used: Double) -> Int { Int((100 - min(max(used, 0), 100)).rounded()) }
        session = report.session.map { left($0.used) }
        sessionEnds = report.session?.ends.map { Date(timeIntervalSince1970: $0) }
        week = report.week.map { left($0.used) }
        weekDay = report.week?.day
        at = Date(timeIntervalSince1970: report.at)
        self.profile = profile
    }

    /// The five-hour window read about is over, and nothing is known of the
    /// one after it.
    func session(at now: Date) -> Int? {
        if let sessionEnds, sessionEnds <= now { return nil }
        return session
    }

    func isStale(at now: Date) -> Bool { now.timeIntervalSince(at) > 40 * 60 }

    enum Kind { case session, week }

    /// Which limit has just become low. One already low when it was first
    /// seen is no news; the tab shows it.
    static func ranLow(from old: ClaudeLimits?, to new: ClaudeLimits) -> Kind? {
        guard let old, old.profile == new.profile else { return nil }
        if let before = old.week, let now = new.week, before > low, now <= low { return .week }
        if let before = old.session, let now = new.session, before > low, now <= low { return .session }
        return nil
    }
}
