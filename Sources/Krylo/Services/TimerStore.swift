import AppKit

/// A countdown and a stopwatch, both kept as dates rather than as ticking
/// counters.
///
/// Nothing here runs every second. What is on screen is computed from "when
/// it started" or "when it ends" by whoever draws it, at whatever rate it
/// draws; the store itself wakes exactly once, when a countdown is due.
@MainActor
final class TimerStore: ObservableObject {
    enum Mode: String {
        case countdown, stopwatch
    }

    @Published var mode: Mode = .countdown

    // MARK: Focus and break

    /// What the home tile is set to. Focus and break are both the countdown,
    /// each remembering its own length; the third is the stopwatch.
    enum Phase: String, CaseIterable {
        case focus, rest, stopwatch

        var title: String {
            switch self {
            case .focus: localized("Focus")
            case .rest: localized("Break")
            case .stopwatch: localized("Stopwatch")
            }
        }
    }

    @Published private(set) var phase: Phase = .focus

    static let phaseRange: ClosedRange<Double> = 1...90

    private static func key(_ phase: Phase) -> String { "timer.minutes.\(phase.rawValue)" }

    private func minutes(for phase: Phase) -> Double {
        let saved = UserDefaults.standard.double(forKey: Self.key(phase))
        return saved >= 1 ? saved : (phase == .rest ? 5 : 25)
    }

    init() {
        duration = minutes(for: .focus) * 60
    }

    func choose(_ next: Phase) {
        guard next != phase else { return }
        phase = next
        if next == .stopwatch {
            mode = .stopwatch
            pauseCountdown()
        } else {
            mode = .countdown
            pauseStopwatch()
            resetCountdown()
            duration = minutes(for: next) * 60
        }
    }

    var isRunning: Bool { phase == .stopwatch ? isStopwatchRunning : isCountdownRunning }

    func toggle() {
        if phase == .stopwatch {
            if isStopwatchRunning { pauseStopwatch() } else { startStopwatch() }
        } else if isCountdownRunning {
            pauseCountdown()
        } else {
            startCountdown()
        }
    }

    /// Set by dragging the ruler. While it is dragged the countdown waits.
    func setMinutes(_ value: Double) {
        guard phase != .stopwatch else { return }
        let held = min(max(value, Self.phaseRange.lowerBound), Self.phaseRange.upperBound)
        acknowledge()
        if isCountdownRunning { pauseCountdown() }
        pausedRemaining = nil
        duration = held * 60
        UserDefaults.standard.set(held, forKey: Self.key(phase))
    }

    /// Focus over — the tile stands ready for a break, and the other way
    /// round. Nothing starts by itself.
    private func turnOver() {
        guard phase != .stopwatch, mode == .countdown else { return }
        phase = phase == .focus ? .rest : .focus
        duration = minutes(for: phase) * 60
    }

    // MARK: Countdown

    /// What the countdown is set to, in seconds.
    @Published private(set) var duration: TimeInterval = 5 * 60
    /// When the running countdown reaches zero; nil when it is not running.
    @Published private(set) var endsAt: Date?
    /// Time left on a paused countdown.
    @Published private(set) var pausedRemaining: TimeInterval?
    /// Set when a countdown reached zero, until it is acknowledged — opening
    /// the tab, or starting anything new. The folded notch shows it.
    @Published private(set) var finishedAt: Date?

    private var finishTask: Task<Void, Never>?

    static let presets: [Int] = [1, 3, 5, 10, 15, 25, 45, 60]

    var isCountdownRunning: Bool { endsAt != nil }
    var isCountdownPaused: Bool { pausedRemaining != nil }

    func remaining(at now: Date = Date()) -> TimeInterval {
        if let endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        if let pausedRemaining { return pausedRemaining }
        return duration
    }

    func setPreset(minutes: Int) {
        guard !isCountdownRunning else { return }
        acknowledge()
        pausedRemaining = nil
        duration = TimeInterval(minutes * 60)
    }

    /// One minute up or down, never below one minute or past ten hours.
    func adjust(minutes: Int) {
        guard !isCountdownRunning else { return }
        acknowledge()
        let base = pausedRemaining ?? duration
        let next = min(max(base + TimeInterval(minutes * 60), 60), 10 * 3600)
        if pausedRemaining != nil {
            pausedRemaining = next
        } else {
            duration = next
        }
    }

    func startCountdown() {
        acknowledge()
        let left = pausedRemaining ?? duration
        guard left > 0 else { return }
        pausedRemaining = nil
        endsAt = Date().addingTimeInterval(left)
        scheduleFinish()
    }

    func pauseCountdown() {
        guard let endsAt else { return }
        pausedRemaining = max(0, endsAt.timeIntervalSinceNow)
        self.endsAt = nil
        finishTask?.cancel()
        finishTask = nil
    }

    func resetCountdown() {
        finishTask?.cancel()
        finishTask = nil
        endsAt = nil
        pausedRemaining = nil
        acknowledge()
    }

    /// The finish signal has been seen.
    func acknowledge() {
        finishedAt = nil
    }

    /// Sleeps until the end date, then checks it again: `Task.sleep` keeps
    /// counting while the Mac sleeps, but a wall clock moved by hand would
    /// not, so the date is the judge and the sleep only the wait.
    private func scheduleFinish() {
        finishTask?.cancel()
        finishTask = Task { [weak self] in
            while let left = self?.endsAt?.timeIntervalSinceNow, left > 0.05 {
                try? await Task.sleep(for: .seconds(left))
                if Task.isCancelled { return }
            }
            if Task.isCancelled { return }
            self?.finish()
        }
    }

    private func finish() {
        guard endsAt != nil else { return }
        endsAt = nil
        finishTask = nil
        finishedAt = Date()
        turnOver()
        ring()
    }

    /// Three chimes, a beat apart.
    private func ring() {
        Task { @MainActor [weak self] in
            for _ in 0..<3 {
                guard self?.finishedAt != nil else { return }
                NSSound(named: NSSound.Name("Glass"))?.play()
                try? await Task.sleep(for: .milliseconds(900))
            }
        }
    }

    // MARK: Stopwatch

    /// When the running stopwatch was last started.
    @Published private(set) var stopwatchStartedAt: Date?
    /// Time banked from earlier runs, before the last pause.
    @Published private(set) var stopwatchBanked: TimeInterval = 0
    /// Lap marks, as total elapsed time at the moment each was taken; newest first.
    @Published private(set) var laps: [TimeInterval] = []

    var isStopwatchRunning: Bool { stopwatchStartedAt != nil }
    var hasStopwatchTime: Bool { isStopwatchRunning || stopwatchBanked > 0 }

    func elapsed(at now: Date = Date()) -> TimeInterval {
        stopwatchBanked + (stopwatchStartedAt.map { now.timeIntervalSince($0) } ?? 0)
    }

    func startStopwatch() {
        guard stopwatchStartedAt == nil else { return }
        stopwatchStartedAt = Date()
    }

    func pauseStopwatch() {
        guard let stopwatchStartedAt else { return }
        stopwatchBanked += Date().timeIntervalSince(stopwatchStartedAt)
        self.stopwatchStartedAt = nil
    }

    func lap() {
        guard isStopwatchRunning else { return }
        laps.insert(elapsed(), at: 0)
    }

    func resetStopwatch() {
        stopwatchStartedAt = nil
        stopwatchBanked = 0
        laps = []
    }

    // MARK: Both

    /// Everything back to rest — used when the tab is switched off.
    func reset() {
        resetCountdown()
        resetStopwatch()
    }

    /// "4:59", "1:02:03" — hours only when there are any.
    nonisolated static func clock(_ seconds: TimeInterval, tenths: Bool = false, countdown: Bool = false) -> String {
        let value = max(0, seconds)
        // A countdown shows the second it is in, not the one it has left: 4:59.4
        // reads as 5:00 for its first second, like every kitchen timer. A
        // stopwatch shows whole seconds passed.
        let whole = countdown ? Int(value.rounded(.up)) : Int(value)
        let h = whole / 3600, m = (whole % 3600) / 60, s = whole % 60
        var text = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        if tenths {
            text += String(format: ".%d", Int((value - Double(Int(value))) * 10))
        }
        return text
    }
}
