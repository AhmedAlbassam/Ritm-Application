import SwiftUI

/// Springy press-down effect for tactile buttons.
/// Any non-default style also keeps buttons individually tappable inside `Form` rows.
struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

extension View {
    /// Rounded card surface used throughout the app.
    func cardStyle(cornerRadius: CGFloat = 22) -> some View {
        background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 4)
    }
}

extension LinearGradient {
    /// The current theme's gradient.
    static var brand: LinearGradient {
        LinearGradient(colors: ThemeStore.shared.theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Side by side normally; stacked vertically at accessibility text sizes,
/// so large text never has to break words to fit.
struct AdaptiveStack<Content: View>: View {
    var spacing: CGFloat = 12
    var alignment: VerticalAlignment = .center
    @ViewBuilder var content: () -> Content

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout(content)
    }
}
