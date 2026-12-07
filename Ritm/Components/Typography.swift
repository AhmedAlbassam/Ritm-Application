import SwiftUI
import UIKit

/// The language the app is currently running in.
enum AppLanguage {
    static var isArabic: Bool {
        (Bundle.main.preferredLocalizations.first ?? "en").hasPrefix("ar")
    }
}

/// Ritm's heading typography. In Arabic, headings use El Messiri (the font of the رتم logo)
/// so the Arabic version feels designed rather than translated. In English the system font
/// is kept. Body text stays in the system font everywhere for readability.
enum RitmFont {
    static let bold = "ElMessiri-Bold"
    static let semiBold = "ElMessiri-SemiBold"

    /// Default point sizes of the iOS text styles (at the standard text size).
    static func baseSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    static func fontName(for weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: bold
        default: semiBold
        }
    }

    /// Uses El Messiri for navigation bar titles when the app is in Arabic.
    static func applyNavigationBarFonts() {
        guard AppLanguage.isArabic,
              let large = UIFont(name: bold, size: 34),
              let inline = UIFont(name: semiBold, size: 18)
        else { return }
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large),
        ]
        UINavigationBar.appearance().titleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline),
        ]
    }
}

extension Font {
    /// A heading font that follows Dynamic Type: El Messiri in Arabic, the system font in English.
    static func ritm(_ style: Font.TextStyle, weight: Font.Weight = .bold, design: Font.Design = .default) -> Font {
        if AppLanguage.isArabic {
            // Arabic glyphs in El Messiri read a touch small next to SF; nudge them up.
            return .custom(RitmFont.fontName(for: weight), size: RitmFont.baseSize(for: style) * 1.05, relativeTo: style)
        }
        return .system(style, design: design).weight(weight)
    }

    /// A fixed-size heading (for share images and big display numbers with text).
    static func ritm(size: CGFloat, weight: Font.Weight = .bold, design: Font.Design = .default) -> Font {
        if AppLanguage.isArabic {
            return .custom(RitmFont.fontName(for: weight), fixedSize: size * 1.05)
        }
        return .system(size: size, weight: weight, design: design)
    }
}
