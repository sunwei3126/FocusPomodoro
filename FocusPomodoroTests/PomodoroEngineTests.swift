import SwiftData
import XCTest
@testable import FocusPomodoro

final class PomodoroEngineTests: XCTestCase {
    private let wall = Date(timeIntervalSince1970: 1_700_000_000)

    func testStartSchedulesFullIntervalAndKeepsWallStart() {
        var engine = PomodoroEngine.fresh(totalSeconds: 25 * 60)
        let clock = ContinuousClock.now
        let effect = engine.start(at: wall, clock: clock)

        XCTAssertEqual(effect, .scheduleNotification(1500))
        XCTAssertTrue(engine.isRunning)
        XCTAssertEqual(engine.wallStart, wall)
        XCTAssertEqual(engine.endDate, wall.addingTimeInterval(1500))
        XCTAssertEqual(engine.armedSeconds, 1500)
    }

    func testRefreshCountsDownFromEndDate() {
        var engine = PomodoroEngine.fresh()
        let clock = ContinuousClock.now
        _ = engine.start(at: wall, clock: clock)

        let effect = engine.refresh(at: wall.addingTimeInterval(10), clock: clock.advanced(by: .seconds(10)))

        XCTAssertEqual(effect, .none)
        XCTAssertEqual(engine.remainingSeconds, 1490)
    }

    func testPauseDoesNotRecordAndResumeKeepsOriginalStart() {
        var engine = PomodoroEngine.fresh()
        let startClock = ContinuousClock.now
        _ = engine.start(at: wall, clock: startClock)
        engine.activity = "写文章"

        let pausedAt = startClock.advanced(by: .seconds(600))
        let pauseEffect = engine.pause(at: wall.addingTimeInterval(600), clock: pausedAt)

        XCTAssertEqual(pauseEffect, .cancelNotification)
        XCTAssertFalse(engine.isRunning)
        XCTAssertNil(engine.endDate)
        XCTAssertEqual(engine.remainingSeconds, 900)
        XCTAssertEqual(engine.wallStart, wall)

        let laterWall = wall.addingTimeInterval(1000)
        let resumeClock = startClock.advanced(by: .seconds(1000))
        let resume = engine.start(at: laterWall, clock: resumeClock)

        XCTAssertEqual(resume, .scheduleNotification(900))
        XCTAssertEqual(engine.wallStart, wall)
        XCTAssertEqual(engine.endDate, laterWall.addingTimeInterval(900))
    }

    func testResetVoidsTheRound() {
        var engine = PomodoroEngine.fresh()
        let clock = ContinuousClock.now
        _ = engine.start(at: wall, clock: clock)
        _ = engine.refresh(at: wall.addingTimeInterval(100), clock: clock.advanced(by: .seconds(100)))

        let effect = engine.reset()

        XCTAssertEqual(effect, .cancelNotification)
        XCTAssertEqual(engine.remainingSeconds, engine.totalSeconds)
        XCTAssertNil(engine.wallStart)
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.refresh(at: wall.addingTimeInterval(2000), clock: clock.advanced(by: .seconds(2000))), .none)
    }

    func testCompletionRecordsContinuousDurationAndIgnoresASecondRefresh() {
        var engine = PomodoroEngine.fresh(totalSeconds: 1500)
        engine.activity = "  阅读  "
        let clock = ContinuousClock.now
        _ = engine.start(at: wall, clock: clock)

        let ring = wall.addingTimeInterval(1500)
        let effect = engine.refresh(at: ring, clock: clock.advanced(by: .seconds(1500)))

        XCTAssertEqual(
            effect,
            .record(TimeEntryDraft(start: wall, stop: ring, duration: 1500, activity: "阅读"))
        )
        XCTAssertEqual(engine.remainingSeconds, 0)
        XCTAssertFalse(engine.isRunning)
        XCTAssertEqual(engine.refresh(at: ring.addingTimeInterval(5), clock: clock.advanced(by: .seconds(1505))), .none)
    }

    func testLateObservationDoesNotExtendDurationPastTheRing() {
        var engine = PomodoroEngine.fresh(totalSeconds: 1500)
        let clock = ContinuousClock.now
        _ = engine.start(at: wall, clock: clock)

        let effect = engine.refresh(
            at: wall.addingTimeInterval(1600),
            clock: clock.advanced(by: .seconds(1600))
        )

        guard case .record(let draft) = effect else {
            return XCTFail("expected a record")
        }
        XCTAssertEqual(draft.duration, 1500, accuracy: 0.001)
        XCTAssertEqual(draft.stop, wall.addingTimeInterval(1500))
    }

    func testWallClockJumpForwardRecordsOnlyContinuousElapsed() {
        var engine = PomodoroEngine.fresh(totalSeconds: 1500)
        let clock = ContinuousClock.now
        _ = engine.start(at: wall, clock: clock)

        let effect = engine.refresh(
            at: wall.addingTimeInterval(1500),
            clock: clock.advanced(by: .seconds(30))
        )

        guard case .record(let draft) = effect else {
            return XCTFail("expected a record")
        }
        XCTAssertEqual(draft.duration, 30, accuracy: 0.001)
    }

    func testPauseGapIsExcludedFromDuration() {
        var engine = PomodoroEngine.fresh(totalSeconds: 1500)
        let clock = ContinuousClock.now
        _ = engine.start(at: wall, clock: clock)
        _ = engine.pause(at: wall.addingTimeInterval(600), clock: clock.advanced(by: .seconds(600)))

        let resumeWall = wall.addingTimeInterval(1000)
        let resumeClock = clock.advanced(by: .seconds(1000))
        _ = engine.start(at: resumeWall, clock: resumeClock)

        let effect = engine.refresh(
            at: resumeWall.addingTimeInterval(900),
            clock: resumeClock.advanced(by: .seconds(900))
        )

        guard case .record(let draft) = effect else {
            return XCTFail("expected a record")
        }
        XCTAssertEqual(draft.start, wall)
        XCTAssertEqual(draft.duration, 1500, accuracy: 0.001)
    }

    func testEmptyActivityIsStoredAsFocus() {
        XCTAssertEqual(PomodoroEngine.storedActivity("   "), "专注")
        XCTAssertEqual(PomodoroEngine.storedActivity("写代码"), "写代码")
    }

    func testLaunchArgumentOverridesDefaultLength() {
        XCTAssertEqual(PomodoroEngine.totalSeconds(from: ["App"]), 1500)
        XCTAssertEqual(PomodoroEngine.totalSeconds(from: ["App", "-PomodoroSeconds", "4"]), 4)
        XCTAssertEqual(PomodoroEngine.totalSeconds(from: ["App", "-PomodoroSeconds", "0"]), 1500)
    }

    func testSnapshotRestoresRunningClockAndCompletesOnce() throws {
        let defaults = try makeDefaults()
        let clock = ContinuousClock()
        var engine = PomodoroEngine.fresh(totalSeconds: 1500)
        let startClock = clock.now
        _ = engine.start(at: wall, clock: startClock)
        engine.activity = "笔记"
        RoundStore.save(engine, defaults: defaults, clock: clock)

        let restored = try XCTUnwrap(
            RoundStore.load(defaults: defaults, epoch: clock.systemEpoch, now: clock.now)
        )
        XCTAssertTrue(restored.isRunning)
        XCTAssertEqual(restored.wallStart, wall)
        XCTAssertEqual(restored.activity, "笔记")
        XCTAssertNotNil(restored.runningSince)

        var completed = restored
        let ring = wall.addingTimeInterval(1500)
        let effect = completed.refresh(at: ring, clock: startClock.advanced(by: .seconds(1500)))
        guard case .record(let draft) = effect else {
            return XCTFail("expected a record")
        }
        XCTAssertEqual(draft.duration, 1500, accuracy: 0.05)
        XCTAssertEqual(draft.activity, "笔记")
    }

    func testRebootDropsTheOldClockAnchorAndUsesArmedDuration() throws {
        let defaults = try makeDefaults()
        let clock = ContinuousClock()
        var engine = PomodoroEngine.fresh(totalSeconds: 100)
        _ = engine.start(at: wall, clock: clock.now)
        RoundStore.save(engine, defaults: defaults, clock: clock)

        let data = try XCTUnwrap(defaults.data(forKey: RoundStore.defaultsKey))
        var snapshot = try JSONDecoder().decode(RoundSnapshot.self, from: data)
        snapshot.savedNowOffset += 10_000
        snapshot.runningSinceOffset = (snapshot.runningSinceOffset ?? 0) + 10_000
        defaults.set(try JSONEncoder().encode(snapshot), forKey: RoundStore.defaultsKey)

        let restored = try XCTUnwrap(
            RoundStore.load(defaults: defaults, epoch: clock.systemEpoch, now: clock.now)
        )
        XCTAssertTrue(restored.isRunning)
        XCTAssertNil(restored.runningSince)

        var finished = restored
        let effect = finished.refresh(at: wall.addingTimeInterval(100), clock: clock.now)
        guard case .record(let draft) = effect else {
            return XCTFail("expected a record")
        }
        XCTAssertEqual(draft.duration, 100, accuracy: 0.001)
    }

    func testRebootWithTimeLeftRearmsAndReschedules() throws {
        let defaults = try makeDefaults()
        let clock = ContinuousClock()
        var engine = PomodoroEngine.fresh(totalSeconds: 100)
        _ = engine.start(at: wall, clock: clock.now)
        RoundStore.save(engine, defaults: defaults, clock: clock)

        let data = try XCTUnwrap(defaults.data(forKey: RoundStore.defaultsKey))
        var snapshot = try JSONDecoder().decode(RoundSnapshot.self, from: data)
        snapshot.savedNowOffset += 10_000
        snapshot.endDate = wall.addingTimeInterval(40)
        snapshot.remainingSeconds = 40
        defaults.set(try JSONEncoder().encode(snapshot), forKey: RoundStore.defaultsKey)

        var restored = try XCTUnwrap(
            RoundStore.load(defaults: defaults, epoch: clock.systemEpoch, now: clock.now)
        )
        let effect = restored.refresh(at: wall, clock: clock.now)
        XCTAssertEqual(effect, .scheduleNotification(40))
        XCTAssertNotNil(restored.runningSince)
        XCTAssertEqual(restored.remainingSeconds, 40)
    }

    func testResolveKeepsAnOpenRoundAndAppliesLaunchLengthWhenIdle() throws {
        let defaults = try makeDefaults()
        let clock = ContinuousClock()
        var running = PomodoroEngine.fresh(totalSeconds: 1500)
        _ = running.start(at: wall, clock: clock.now)
        RoundStore.save(running, defaults: defaults, clock: clock)

        let kept = RoundStore.resolve(
            launchTotal: 4,
            defaults: defaults,
            epoch: clock.systemEpoch,
            now: clock.now
        )
        XCTAssertEqual(kept.totalSeconds, 1500)
        XCTAssertTrue(kept.isRunning)

        var idle = PomodoroEngine.fresh(totalSeconds: 1500)
        idle.activity = "下一轮"
        RoundStore.save(idle, defaults: defaults, clock: clock)
        let replaced = RoundStore.resolve(
            launchTotal: 4,
            defaults: defaults,
            epoch: clock.systemEpoch,
            now: clock.now
        )
        XCTAssertEqual(replaced.totalSeconds, 4)
        XCTAssertEqual(replaced.activity, "下一轮")
        XCTAssertFalse(replaced.hasOpenRound)
    }

    func testDailySummaryUsesStopDayAndSumsDuration() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let today = Date(timeIntervalSince1970: 1_700_000_000)
        let yesterday = today.addingTimeInterval(-36 * 3600)
        let entries = [
            TimeEntry(start: yesterday, stop: yesterday.addingTimeInterval(1500), duration: 1500, activity: "旧"),
            TimeEntry(start: today.addingTimeInterval(-1500), stop: today, duration: 1500, activity: "甲"),
            TimeEntry(start: today, stop: today.addingTimeInterval(1500), duration: 900, activity: "乙")
        ]

        let matched = DailySummary.entries(entries, on: today, calendar: calendar)
        XCTAssertEqual(matched.map(\.activity), ["甲", "乙"])
        XCTAssertEqual(DailySummary.duration(of: matched), 2400, accuracy: 0.001)
        XCTAssertEqual(DailySummary.text(count: 2, duration: 2400), "今日 2 个番茄 · 40 分钟")
        XCTAssertEqual(DailySummary.format(0), "0 分钟")
        XCTAssertEqual(DailySummary.format(45), "45 秒")
        XCTAssertEqual(DailySummary.format(90), "1 分 30 秒")
        XCTAssertEqual(DailySummary.format(3600), "1 小时")
        XCTAssertEqual(DailySummary.format(5400), "1 小时 30 分钟")
    }

    @MainActor
    func testTimeEntryPersistsInMemory() throws {
        let container = try ModelContainer(
            for: TimeEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let start = wall
        let stop = wall.addingTimeInterval(1500)
        context.insert(TimeEntry(start: start, stop: stop, duration: 1500, activity: "专注"))
        try context.save()

        let stored = try context.fetch(FetchDescriptor<TimeEntry>())
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored[0].activity, "专注")
        XCTAssertEqual(stored[0].duration, 1500, accuracy: 0.001)
        XCTAssertEqual(stored[0].start, start)
        XCTAssertEqual(stored[0].stop, stop)
    }

    private func makeDefaults() throws -> UserDefaults {
        let name = "PomodoroEngineTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}
