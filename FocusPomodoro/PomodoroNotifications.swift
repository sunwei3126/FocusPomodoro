import Foundation
import UserNotifications

@MainActor
enum PomodoroNotifications {
    static let requestIdentifier = "focus-pomodoro-complete"
    private static var token = UUID()

    static func schedule(after seconds: TimeInterval) async {
        guard seconds > 0 else { return }
        let myToken = UUID()
        token = myToken
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard token == myToken else { return }
        guard granted else { return }

        let content = UNMutableNotificationContent()
        content.title = "专注番茄钟"
        content.body = "本轮专注已完成"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let request = UNNotificationRequest(
            identifier: requestIdentifier,
            content: content,
            trigger: trigger
        )
        center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
        try? await center.add(request)
        if token != myToken {
            center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
        }
    }

    static func cancelPending() {
        token = UUID()
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
    }
}

final class PomodoroNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PomodoroNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
