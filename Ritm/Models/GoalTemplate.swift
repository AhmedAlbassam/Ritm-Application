import Foundation

/// A starter idea offered in the empty state to pre-fill the Add Goal sheet.
struct GoalTemplate: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let category: GoalCategory
    let targetDays: Int
    var emoji: String = "✨"

    /// A wider set of ideas for the onboarding "pick your first goal" step.
    static let onboarding: [GoalTemplate] = [
        GoalTemplate(title: String(localized: "Walk for 30 min daily"), category: .health, targetDays: 30, emoji: "🚶"),
        GoalTemplate(title: String(localized: "Drink 8 glasses of water"), category: .health, targetDays: 21, emoji: "💧"),
        GoalTemplate(title: String(localized: "Read 10 pages"), category: .learning, targetDays: 21, emoji: "📚"),
        GoalTemplate(title: String(localized: "Meditate for 10 minutes"), category: .personal, targetDays: 21, emoji: "🧘"),
        GoalTemplate(title: String(localized: "Sleep before 11 PM"), category: .habits, targetDays: 14, emoji: "😴"),
        GoalTemplate(title: String(localized: "No phone for the first hour"), category: .habits, targetDays: 21, emoji: "📵"),
        GoalTemplate(title: String(localized: "Deep work for 1 hour"), category: .work, targetDays: 14, emoji: "💻"),
        GoalTemplate(title: String(localized: "Save a little every day"), category: .finance, targetDays: 30, emoji: "💰"),
        GoalTemplate(title: String(localized: "Learn 5 new words"), category: .learning, targetDays: 30, emoji: "🗣️"),
    ]

    static let suggestions: [GoalTemplate] = [
        GoalTemplate(title: String(localized: "Walk for 30 min daily"), category: .health, targetDays: 30),
        GoalTemplate(title: String(localized: "Read 10 pages"), category: .learning, targetDays: 21),
        GoalTemplate(title: String(localized: "Deep work for 1 hour"), category: .work, targetDays: 14),
        GoalTemplate(title: String(localized: "No takeout spending"), category: .finance, targetDays: 30),
    ]
}

/// Drives `.sheet(item:)` for creating a new goal, optionally from a template.
struct AddGoalRequest: Identifiable {
    let id = UUID()
    var template: GoalTemplate?
}
