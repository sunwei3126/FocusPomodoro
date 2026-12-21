import Foundation

enum DailySummary {
    static func entries(
        _ entries: [TimeEntry],
        on day: Date,
        calendar: Calendar = .current
    ) -> [TimeEntry] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return entries.filter { $0.stop >= start && $0.stop < end }
    }

    static func duration(of entries: [TimeEntry]) -> TimeInterval {
        entries.reduce(0) { $0 + $1.duration }
    }

    static func text(count: Int, duration: TimeInterval) -> String {
        "今日 \(count) 个番茄 · \(format(duration))"
    }

    static func format(_ duration: TimeInterval) -> String {
        let total = max(0, Int(duration.rounded()))
        if total == 0 {
            return "0 分钟"
        }
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) 小时 \(minutes) 分钟" : "\(hours) 小时"
        }
        if minutes > 0 {
            return seconds > 0 ? "\(minutes) 分 \(seconds) 秒" : "\(minutes) 分钟"
        }
        return "\(seconds) 秒"
    }
}
