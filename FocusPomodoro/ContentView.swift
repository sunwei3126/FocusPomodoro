import SwiftUI
import Combine

struct ContentView: View {
    private let totalSeconds = 25 * 60

    @State private var remainingSeconds = 25 * 60
    @State private var isRunning = false
    @State private var endDate: Date?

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

            VStack(spacing: 36) {
                VStack(spacing: 8) {
                    Text("专注番茄钟")
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(statusText)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }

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
                        .animation(.linear(duration: 0.2), value: remainingSeconds)

                    Text(timeText)
                        .font(.system(size: 64, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .frame(width: 260, height: 260)

                HStack(spacing: 16) {
                    Button(action: toggle) {
                        Text(isRunning ? "暂停" : "开始")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color(red: 0.95, green: 0.42, blue: 0.32))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    Button(action: reset) {
                        Text("重置")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.white.opacity(0.12))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(.horizontal, 28)
            }
            .padding(.bottom, 24)
        }
        .onReceive(ticker) { now in
            tick(now: now)
        }
    }

    private var timeText: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private var progress: CGFloat {
        CGFloat(remainingSeconds) / CGFloat(totalSeconds)
    }

    private var statusText: String {
        if remainingSeconds == 0 {
            return "本轮专注已完成"
        }
        if isRunning {
            return "专注进行中"
        }
        if remainingSeconds < totalSeconds {
            return "已暂停"
        }
        return "准备开始 25 分钟专注"
    }

    private func toggle() {
        if remainingSeconds == 0 {
            remainingSeconds = totalSeconds
        }
        if isRunning {
            isRunning = false
            endDate = nil
        } else {
            isRunning = true
            endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        }
    }

    private func reset() {
        isRunning = false
        endDate = nil
        remainingSeconds = totalSeconds
    }

    private func tick(now: Date) {
        guard isRunning, let endDate else { return }
        let left = Int(ceil(endDate.timeIntervalSince(now)))
        if left <= 0 {
            remainingSeconds = 0
            isRunning = false
            self.endDate = nil
        } else {
            remainingSeconds = left
        }
    }
}

#Preview {
    ContentView()
}
