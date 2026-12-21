import Combine
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \TimeEntry.stop, order: .reverse) private var entries: [TimeEntry]

    @State private var engine = PomodoroEngine.fresh(
        totalSeconds: PomodoroEngine.totalSeconds(from: ProcessInfo.processInfo.arguments)
    )
    @State private var didRestore = false
    @FocusState private var activityFocused: Bool

    private let ticker = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.10, blue: 0.09),
                    Color(red: 0.22, green: 0.12, blue: 0.10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 28) {
                VStack(spacing: 8) {
                    Text("专注番茄钟")
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(statusText)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(summaryText)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                        .accessibilityIdentifier("dailySummary")
                }

                TextField(
                    "",
                    text: activityBinding,
                    prompt: Text("这一轮在做什么").foregroundStyle(.white.opacity(0.72))
                )
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .focused($activityFocused)
                    .submitLabel(.done)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 28)
                    .accessibilityIdentifier("activityField")

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            Color(red: 0.95, green: 0.42, blue: 0.32),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.2), value: displayedRemaining)

                    Text(timeText)
                        .font(.system(size: 64, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("remainingTime")
                }
                .frame(width: 260, height: 260)

                HStack(spacing: 16) {
                    Button(action: toggle) {
                        Text(engine.isRunning ? "暂停" : "开始")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color(red: 0.95, green: 0.42, blue: 0.32))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .accessibilityIdentifier("toggleButton")

                    Button(action: reset) {
                        Text("重置")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.white.opacity(0.12))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .accessibilityIdentifier("resetButton")
                }
                .padding(.horizontal, 28)
            }
            .padding(.bottom, 24)
        }
        .onReceive(ticker) { now in
            restoreIfNeeded()
            handle(engine.refresh(at: now, clock: ContinuousClock.now))
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            restoreIfNeeded()
            if phase == .active {
                handle(engine.refresh(at: Date(), clock: ContinuousClock.now))
            } else {
                RoundStore.save(engine)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    activityFocused = false
                }
            }
        }
    }

    private var activityBinding: Binding<String> {
        Binding(
            get: { engine.activity },
            set: { newValue in
                engine.activity = newValue
                RoundStore.save(engine)
            }
        )
    }

    private var displayedRemaining: Int {
        if engine.isRunning, let endDate = engine.endDate {
            return PomodoroEngine.remaining(until: endDate, now: Date())
        }
        return engine.remainingSeconds
    }

    private var timeText: String {
        let minutes = displayedRemaining / 60
        let seconds = displayedRemaining % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private var progress: CGFloat {
        guard engine.totalSeconds > 0 else { return 0 }
        return CGFloat(displayedRemaining) / CGFloat(engine.totalSeconds)
    }

    private var statusText: String {
        if displayedRemaining == 0 {
            return "本轮专注已完成"
        }
        if engine.isRunning {
            return "专注进行中"
        }
        if displayedRemaining < engine.totalSeconds {
            return "已暂停"
        }
        let minutes = engine.totalSeconds / 60
        let seconds = engine.totalSeconds % 60
        if seconds == 0 {
            return "准备开始 \(minutes) 分钟专注"
        }
        return "准备开始 \(engine.totalSeconds) 秒专注"
    }

    private var summaryText: String {
        let today = DailySummary.entries(entries, on: Date())
        return DailySummary.text(count: today.count, duration: DailySummary.duration(of: today))
    }

    private func toggle() {
        activityFocused = false
        let clock = ContinuousClock.now
        let now = Date()
        if engine.isRunning {
            handle(engine.pause(at: now, clock: clock))
        } else {
            handle(engine.start(at: now, clock: clock))
        }
    }

    private func reset() {
        activityFocused = false
        handle(engine.reset())
    }

    private func restoreIfNeeded() {
        guard !didRestore else { return }
        didRestore = true
        let clock = ContinuousClock()
        engine = RoundStore.resolve(
            launchTotal: PomodoroEngine.totalSeconds(from: ProcessInfo.processInfo.arguments),
            epoch: clock.systemEpoch,
            now: clock.now
        )
    }

    private func handle(_ effect: PomodoroEffect) {
        switch effect {
        case .none:
            break
        case .scheduleNotification(let seconds):
            Task { await PomodoroNotifications.schedule(after: seconds) }
        case .cancelNotification:
            PomodoroNotifications.cancelPending()
        case .record(let draft):
            PomodoroNotifications.cancelPending()
            modelContext.insert(
                TimeEntry(
                    start: draft.start,
                    stop: draft.stop,
                    duration: draft.duration,
                    activity: draft.activity
                )
            )
            try? modelContext.save()
        }
        if effect != .none {
            RoundStore.save(engine)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: TimeEntry.self, inMemory: true)
}
