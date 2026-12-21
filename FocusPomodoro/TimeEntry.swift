import Foundation
import SwiftData

@Model
final class TimeEntry {
    var start: Date
    var stop: Date
    var duration: Double
    var activity: String

    init(start: Date, stop: Date, duration: Double, activity: String) {
        self.start = start
        self.stop = stop
        self.duration = duration
        self.activity = activity
    }
}
