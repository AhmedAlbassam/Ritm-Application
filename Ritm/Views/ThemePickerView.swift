import SwiftData
import SwiftUI

/// Choose the app's color theme. Some themes unlock at higher Achievement levels.
struct ThemePickerView: View {
    @Query private var records: [AchievementRecord]
    @State private var themes = ThemeStore.shared
    @State private var lockedTap = 0
    @State private var lockedMessage: String?

    private var level: Int {
        let unlocked = records.compactMap { record -> Achievement? in
            guard record.key.hasPrefix(AchievementRecord.achievementPrefix) else { return nil }
            return Achievement(rawValue: String(record.key.dropFirst(AchievementRecord.achievementPrefix.count)))
        }
        return Achievement.level(forPoints: Achievement.points(for: unlocked))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "star.circle.fill")
                        .font(.title)
                        .foregroundStyle(.yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("You're Level \(level)")
                            .font(.ritm(.headline))
                        Text("Earn badges in Achievements to level up and unlock more themes.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .cardStyle(cornerRadius: 18)

                if let lockedMessage {
                    Label(lockedMessage, systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(Color.orange.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                ForEach(AppTheme.allCases) { theme in
                    let isLocked = theme.requiredLevel > level
                    ThemeCard(theme: theme, isSelected: themes.theme == theme, isLocked: isLocked) {
                        select(theme, isLocked: isLocked)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Theme")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: themes.theme)
        .sensoryFeedback(.warning, trigger: lockedTap)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: lockedMessage)
    }

    private func select(_ theme: AppTheme, isLocked: Bool) {
        guard !isLocked else {
            lockedTap += 1
            lockedMessage = String(localized: "\(theme.title) unlocks at Level \(theme.requiredLevel).")
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                lockedMessage = nil
            }
            return
        }
        withAnimation(.easeInOut(duration: 0.4)) {
            themes.select(theme)
        }
    }
}

private struct ThemeCard: View {
    let theme: AppTheme
    let isSelected: Bool
    let isLocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                // A mini preview of the Today summary card in this theme.
                ZStack {
                    LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().stroke(.white.opacity(0.25), lineWidth: 6)
                            Circle()
                                .trim(from: 0, to: 0.66)
                                .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: theme.icon)
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 4) {
                            RitmLogo(height: 22)
                            Capsule().fill(.white.opacity(0.8)).frame(width: 90, height: 6)
                            Capsule().fill(.white.opacity(0.5)).frame(width: 60, height: 6)
                        }
                        Spacer()
                        if isSelected {
                            Circle()
                                .fill(.white)
                                .frame(width: 30, height: 30)
                                .overlay(Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(theme.accent))
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                }
                .frame(height: 92)
                .overlay {
                    if isLocked {
                        ZStack {
                            Color.black.opacity(0.45)
                            VStack(spacing: 4) {
                                Image(systemName: "lock.fill")
                                    .font(.title3)
                                Text("Level \(theme.requiredLevel)")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(.white)
                        }
                    }
                }

                HStack {
                    Label(theme.title, systemImage: theme.icon)
                        .font(.ritm(.headline, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(theme.accent)
                            .transition(.scale.combined(with: .opacity))
                    } else if isLocked {
                        Text("Locked")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.secondarySystemGroupedBackground))
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(isSelected ? theme.accent : .clear, lineWidth: 3)
            )
            .shadow(color: (theme.colors.first ?? .clear).opacity(isSelected ? 0.35 : 0.1), radius: isSelected ? 12 : 6, y: 4)
            .scaleEffect(isSelected ? 1 : 0.98)
        }
        .buttonStyle(PressableButtonStyle(scale: 0.97))
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: isSelected)
        .accessibilityLabel(Text(theme.title))
        .accessibilityValue(isLocked ? Text("Locked") : (isSelected ? Text("Selected") : Text("")))
    }
}
