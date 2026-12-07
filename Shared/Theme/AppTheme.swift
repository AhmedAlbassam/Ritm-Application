import SwiftUI

/// App-wide color themes. Shared with the widgets through the App Group.
enum AppTheme: String, CaseIterable, Identifiable {
    case purple, ocean, sunset, forest, desertGold

    var id: String { rawValue }

    var title: String {
        switch self {
        case .purple: String(localized: "Purple")
        case .ocean: String(localized: "Ocean")
        case .sunset: String(localized: "Sunset")
        case .forest: String(localized: "Forest")
        case .desertGold: String(localized: "Desert Gold")
        }
    }

    /// Three gradient stops used for cards, buttons, backgrounds and widgets.
    var colors: [Color] {
        switch self {
        case .purple:
            [Color(red: 0.31, green: 0.36, blue: 0.95), Color(red: 0.48, green: 0.29, blue: 0.92), Color(red: 0.72, green: 0.24, blue: 0.85)]
        case .ocean:
            [Color(red: 0.05, green: 0.40, blue: 0.82), Color(red: 0.08, green: 0.58, blue: 0.86), Color(red: 0.15, green: 0.76, blue: 0.80)]
        case .sunset:
            [Color(red: 0.98, green: 0.47, blue: 0.33), Color(red: 0.93, green: 0.30, blue: 0.48), Color(red: 0.64, green: 0.26, blue: 0.76)]
        case .forest:
            [Color(red: 0.07, green: 0.45, blue: 0.33), Color(red: 0.13, green: 0.58, blue: 0.42), Color(red: 0.36, green: 0.70, blue: 0.42)]
        case .desertGold:
            [Color(red: 0.88, green: 0.62, blue: 0.20), Color(red: 0.80, green: 0.46, blue: 0.16), Color(red: 0.56, green: 0.30, blue: 0.18)]
        }
    }

    /// Solid accent for tints, icons and highlights.
    var accent: Color {
        switch self {
        case .purple: Color(red: 0.36, green: 0.33, blue: 0.90)
        case .ocean: Color(red: 0.06, green: 0.50, blue: 0.85)
        case .sunset: Color(red: 0.92, green: 0.33, blue: 0.44)
        case .forest: Color(red: 0.10, green: 0.52, blue: 0.38)
        case .desertGold: Color(red: 0.80, green: 0.50, blue: 0.14)
        }
    }

    var icon: String {
        switch self {
        case .purple: "sparkles"
        case .ocean: "water.waves"
        case .sunset: "sun.horizon.fill"
        case .forest: "leaf.fill"
        case .desertGold: "sun.dust.fill"
        }
    }

    /// Achievements level needed to unlock the theme.
    var requiredLevel: Int {
        switch self {
        case .purple, .ocean: 1
        case .sunset: 2
        case .forest: 3
        case .desertGold: 4
        }
    }

    static let storageKey = "appTheme"

    /// The saved theme (readable from the app and the widgets).
    static var saved: AppTheme {
        AppTheme(rawValue: SharedStore.defaults.string(forKey: storageKey) ?? "") ?? .purple
    }
}
