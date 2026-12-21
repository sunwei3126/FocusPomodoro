import SwiftData
import SwiftUI
import UserNotifications

@main
struct FocusPomodoroApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = PomodoroNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: TimeEntry.self)
    }
}
