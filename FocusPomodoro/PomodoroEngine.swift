import Foundation

struct TimeEntryDraft: Equatable {
    var start: Date
    var stop: Date
    var duration: TimeInterval
    var activity: String
}

enum PomodoroEffect: Equatable {
    case none
    case scheduleNotification(TimeInterval)
    case cancelNotification
    case record(TimeEntryDraft)
}

struct PomodoroEngine: Equatable {
    var totalSeconds: Int
    var remainingSeconds: Int
    var isRunning: Bool
    var endDate: Date?
    var wallStart: Date?
    var activity: String
    var accumulated: Duration
    var runningSince: ContinuousClock.Instant?
    /// Continuous length armed at the last start or resume. Used when the
    /// process timeline cannot be restored, for example after a reboot.
    var armedSeconds: TimeInterval

    static func fresh(totalSeconds: Int = 25 * 60) -> PomodoroEngine {
        PomodoroEngine(
            totalSeconds: totalSeconds,
            remainingSeconds: totalSeconds,
            isRunning: false,
            endDate: nil,
            wallStart: nil,
            activity: "",
            accumulated: .zero,
            runningSince: nil,
            armedSeconds: 0
        )
    }

    static func totalSeconds(from arguments: [String]) -> Int {
        guard let index = arguments.firstIndex(of: "-PomodoroSeconds"),
              index + 1 < arguments.count,
              let value = Int(arguments[index + 1]),
              value > 0 else {
            return 25 * 60
        }
        return value
    }

    static func remaining(until endDate: Date, now: Date) -> Int {
        max(0, Int(ceil(endDate.timeIntervalSince(now))))
    }

    var hasOpenRound: Bool {
        isRunning || wallStart != nil || remainingSeconds != totalSeconds
    }

    mutating func start(at now: Date, clock: ContinuousClock.Instant) -> PomodoroEffect {
        guard !isRunning else { return .none }
        if remainingSeconds == 0 {
            wallStart = nil
            accumulated = .zero
            runningSince = nil
            armedSeconds = 0
            remainingSeconds = totalSeconds
        }
        if wallStart == nil {
            wallStart = now
        }
        let seconds = remainingSeconds
        runningSince = clock
        armedSeconds = TimeInterval(seconds)
        endDate = now.addingTimeInterval(TimeInterval(seconds))
        isRunning = true
        guard seconds > 0 else { return .none }
        return .scheduleNotification(TimeInterval(seconds))
    }

    mutating func pause(at now: Date, clock: ContinuousClock.Instant) -> PomodoroEffect {
        if case .record(let draft) = refresh(at: now, clock: clock) {
            return .record(draft)
        }
        guard isRunning else { return .cancelNotification }
        bankElapsed(until: clock)
        if let endDate {
            remainingSeconds = Self.remaining(until: endDate, now: now)
        }
        runningSince = nil
        endDate = nil
        isRunning = false
        return .cancelNotification
    }

    mutating func reset() -> PomodoroEffect {
        isRunning = false
        endDate = nil
        wallStart = nil
        accumulated = .zero
        runningSince = nil
        armedSeconds = 0
        remainingSeconds = totalSeconds
        return .cancelNotification
    }

    mutating func refresh(at now: Date, clock: ContinuousClock.Instant) -> PomodoroEffect {
        guard isRunning, let endDate else { return .none }
        let left = Self.remaining(until: endDate, now: now)
        if left > 0, runningSince == nil {
            runningSince = clock
            armedSeconds = TimeInterval(left)
            remainingSeconds = left
            return .scheduleNotification(TimeInterval(left))
        }
        guard left <= 0 else {
            remainingSeconds = left
            return .none
        }

        let duration = measuredDuration(at: now, clock: clock, endDate: endDate)
        let draft = TimeEntryDraft(
            start: wallStart ?? endDate,
            stop: endDate,
            duration: duration,
            activity: Self.storedActivity(activity)
        )
        isRunning = false
        self.endDate = nil
        wallStart = nil
        accumulated = .zero
        runningSince = nil
        armedSeconds = 0
        remainingSeconds = 0
        return .record(draft)
    }

    /// Elapsed running time on `ContinuousClock`. Wall-clock lateness is removed
    /// so a late observation, after the app was suspended, does not add time past the ring.
    func measuredDuration(at now: Date, clock: ContinuousClock.Instant, endDate: Date) -> TimeInterval {
        if runningSince == nil {
            return max(0, accumulated.timeInterval + armedSeconds)
        }
        var raw = accumulated
        if let runningSince, clock > runningSince {
            raw += clock - runningSince
        }
        let late = max(0, now.timeIntervalSince(endDate))
        return max(0, raw.timeInterval - late)
    }

    private mutating func bankElapsed(until clock: ContinuousClock.Instant) {
        guard let runningSince, clock > runningSince else { return }
        accumulated += clock - runningSince
    }

    static func storedActivity(_ activity: String) -> String {
        let trimmed = activity.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "专注" : trimmed
    }
}

extension Duration {
    var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
