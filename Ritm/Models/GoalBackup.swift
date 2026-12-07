import Foundation
import SwiftData

/// A cloud copy of one personal goal and all of its check-ins.
/// Stored at users/{uid}/goals/{goalID}.
struct GoalBackup: Codable, Identifiable, Equatable {
    let id: String
    var title: String
    var category: String
    var targetDays: Int
    var startDay: String
    var reminderEnabled: Bool
    var reminderHour: Int
    var reminderMinute: Int
    var isArchived: Bool
    var createdAt: Date
    /// "yyyy-MM-dd" keys of every achieved day.
    var completedDays: [String]

    init(_ goal: Goal) {
        let time = Calendar.current.dateComponents([.hour, .minute], from: goal.reminderTime)
        id = goal.id.uuidString
        title = goal.title
        category = goal.categoryRawValue
        targetDays = goal.targetDays
        startDay = DayKey.string(from: goal.startDate)
        reminderEnabled = goal.reminderEnabled
        reminderHour = time.hour ?? 9
        reminderMinute = time.minute ?? 0
        isArchived = goal.isArchived
        createdAt = goal.createdAt
        completedDays = goal.completedDates.map(DayKey.string).sorted()
    }

    init(id: String, title: String, category: String, targetDays: Int, startDay: String,
         reminderEnabled: Bool, reminderHour: Int, reminderMinute: Int, isArchived: Bool,
         createdAt: Date, completedDays: [String]) {
        self.id = id
        self.title = title
        self.category = category
        self.targetDays = targetDays
        self.startDay = startDay
        self.reminderEnabled = reminderEnabled
        self.reminderHour = reminderHour
        self.reminderMinute = reminderMinute
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.completedDays = completedDays
    }

    /// Creates a local goal (with the same ID) from this backup and inserts it.
    @discardableResult
    func restore(into context: ModelContext) -> Goal {
        let reminder = Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: .now) ?? Goal.defaultReminderTime
        let goal = Goal(
            title: title,
            category: GoalCategory(rawValue: category) ?? .personal,
            targetDays: targetDays,
            startDate: DayKey.date(from: startDay) ?? createdAt,
            reminderEnabled: reminderEnabled,
            reminderTime: reminder,
            isArchived: isArchived
        )
        if let uuid = UUID(uuidString: id) { goal.id = uuid }
        goal.createdAt = createdAt
        context.insert(goal)
        addMissingCheckIns(to: goal)
        return goal
    }

    /// Adds any check-ins from the backup that the local goal doesn't have yet.
    /// Returns how many were added.
    @discardableResult
    func addMissingCheckIns(to goal: Goal) -> Int {
        let existing = Set(goal.completedDates.map(DayKey.string))
        var added = 0
        for key in completedDays where !existing.contains(key) {
            guard let date = DayKey.date(from: key) else { continue }
            goal.setAchieved(true, on: date)
            added += 1
        }
        return added
    }
}
