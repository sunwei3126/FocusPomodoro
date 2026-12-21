import Foundation

struct RoundSnapshot: Codable, Equatable {
    var totalSeconds: Int
    var remainingSeconds: Int
    var isRunning: Bool
    var endDate: Date?
    var wallStart: Date?
    var activity: String
    var accumulatedSeconds: Double
    var runningSinceOffset: Double?
    var armedSeconds: Double
    var savedNowOffset: Double
}

enum RoundStore {
    static let defaultsKey = "focusPomodoro.round.v1"

    static func save(
        _ engine: PomodoroEngine,
        defaults: UserDefaults = .standard,
        clock: ContinuousClock = ContinuousClock()
    ) {
        let epoch = clock.systemEpoch
        let now = clock.now
        let snapshot = RoundSnapshot(
            totalSeconds: engine.totalSeconds,
            remainingSeconds: engine.remainingSeconds,
            isRunning: engine.isRunning,
            endDate: engine.endDate,
            wallStart: engine.wallStart,
            activity: engine.activity,
            accumulatedSeconds: engine.accumulated.timeInterval,
            runningSinceOffset: engine.runningSince.map { ($0 - epoch).timeInterval },
            armedSeconds: engine.armedSeconds,
            savedNowOffset: (now - epoch).timeInterval
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    static func load(
        defaults: UserDefaults = .standard,
        epoch: ContinuousClock.Instant,
        now: ContinuousClock.Instant
    ) -> PomodoroEngine? {
        guard let data = defaults.data(forKey: defaultsKey),
              let snapshot = try? JSONDecoder().decode(RoundSnapshot.self, from: data) else {
            return nil
        }
        return engine(from: snapshot, epoch: epoch, now: now)
    }

    static func resolve(
        launchTotal: Int,
        defaults: UserDefaults = .standard,
        epoch: ContinuousClock.Instant,
        now: ContinuousClock.Instant
    ) -> PomodoroEngine {
        guard let restored = load(defaults: defaults, epoch: epoch, now: now) else {
            return .fresh(totalSeconds: launchTotal)
        }
        if restored.hasOpenRound {
            return restored
        }
        var fresh = PomodoroEngine.fresh(totalSeconds: launchTotal)
        fresh.activity = restored.activity
        return fresh
    }

    static func engine(
        from snapshot: RoundSnapshot,
        epoch: ContinuousClock.Instant,
        now: ContinuousClock.Instant
    ) -> PomodoroEngine {
        var engine = PomodoroEngine.fresh(totalSeconds: snapshot.totalSeconds)
        engine.remainingSeconds = snapshot.remainingSeconds
        engine.isRunning = snapshot.isRunning
        engine.endDate = snapshot.endDate
        engine.wallStart = snapshot.wallStart
        engine.activity = snapshot.activity
        engine.accumulated = .seconds(snapshot.accumulatedSeconds)
        engine.armedSeconds = snapshot.armedSeconds

        let nowOffset = (now - epoch).timeInterval
        let timelineUsable = snapshot.savedNowOffset <= nowOffset + 1
        if snapshot.isRunning, timelineUsable, let offset = snapshot.runningSinceOffset {
            engine.runningSince = epoch.advanced(by: .seconds(offset))
        } else {
            engine.runningSince = nil
        }
        return engine
    }
}
