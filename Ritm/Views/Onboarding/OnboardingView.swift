import SwiftData
import SwiftUI

/// First-launch intro: three animated pages, then pick your first goals.
struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    @State private var page = 0
    @State private var selected: Set<UUID> = []
    @State private var wantsReminder = true
    @State private var isFinishing = false

    private let pageCount = 4

    var body: some View {
        ZStack {
            AnimatedAuthBackground()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if page < pageCount - 1 {
                        Button("Skip") {
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { page = pageCount - 1 }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 20)
                        .transition(.opacity)
                    }
                }
                .frame(height: 44)

                TabView(selection: $page) {
                    WelcomePage(isActive: page == 0).tag(0)
                    HabitsPage(isActive: page == 1).tag(1)
                    FriendsPage(isActive: page == 2).tag(2)
                    GoalPickPage(selected: $selected, wantsReminder: $wantsReminder).tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomBar
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: page)
        .sensoryFeedback(.selection, trigger: page)
    }

    // MARK: Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if page < pageCount - 1 {
            HStack {
                HStack(spacing: 8) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Capsule()
                            .fill(.white.opacity(index == page ? 1 : 0.35))
                            .frame(width: index == page ? 26 : 8, height: 8)
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.75), value: page)
                .accessibilityElement()
                .accessibilityLabel(Text("Page \(page + 1) of \(pageCount)"))

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { page += 1 }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(.white.opacity(0.25), lineWidth: 3)
                        Circle()
                            .trim(from: 0, to: Double(page + 1) / Double(pageCount))
                            .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: page)
                        Circle()
                            .fill(.white)
                            .padding(7)
                        Image(systemName: "arrow.right")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color.ritmAccent)
                            .flipsForRightToLeftLayoutDirection(true)
                    }
                    .frame(width: 72, height: 72)
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(Text("Next"))
            }
        } else {
            Button(action: finish) {
                HStack(spacing: 8) {
                    if isFinishing {
                        ProgressView().tint(Color.ritmAccent)
                    } else {
                        if selected.isEmpty {
                            Text("Skip for now")
                        } else {
                            Text("Start my journey")
                            Image(systemName: "sparkles")
                        }
                    }
                }
                .font(.ritm(.headline))
                .foregroundStyle(Color.ritmAccent)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(.white, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 14, y: 6)
            }
            .buttonStyle(PressableButtonStyle(scale: 0.97))
            .disabled(isFinishing)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Finish

    private func finish() {
        isFinishing = true
        let templates = GoalTemplate.onboarding.filter { selected.contains($0.id) }
        var created: [Goal] = []
        for template in templates {
            let goal = Goal(
                title: template.title,
                category: template.category,
                targetDays: template.targetDays,
                reminderEnabled: wantsReminder
            )
            modelContext.insert(goal)
            created.append(goal)
        }
        if !created.isEmpty {
            AppEvents.goalsDidChange(in: modelContext)
        }

        Task {
            if wantsReminder && !created.isEmpty {
                // Asks for notification permission right after the user opted in.
                for goal in created {
                    await NotificationManager.shared.scheduleReminder(for: goal)
                }
            }
            withAnimation(.easeInOut(duration: 0.5)) {
                hasCompletedOnboarding = true
            }
        }
    }
}

// MARK: - Shared page layout

private struct PageText: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let isActive: Bool

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.ritm(.largeTitle, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .opacity(isActive ? 1 : 0)
        .offset(y: isActive ? 0 : 20)
        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(isActive ? 0.25 : 0), value: isActive)
    }
}

// MARK: - Page 1: Welcome

private struct WelcomePage: View {
    let isActive: Bool

    @State private var showLogo = false
    @State private var ripple = false
    @State private var beat = false

    var body: some View {
        VStack(spacing: 30) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .stroke(.white.opacity(0.35), lineWidth: 2)
                        .frame(width: 190, height: 190)
                        .scaleEffect(ripple ? 1.9 : 0.85)
                        .opacity(ripple ? 0 : 0.9)
                        .animation(
                            ripple ? .easeOut(duration: 2.6).repeatForever(autoreverses: false).delay(Double(index) * 0.85) : .default,
                            value: ripple
                        )
                }
                Circle()
                    .fill(.white.opacity(0.14))
                    .frame(width: 190, height: 190)
                    .scaleEffect(showLogo ? 1 : 0.5)

                RitmLogo(height: 96)
                    .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
                    .scaleEffect(showLogo ? (beat ? 1.06 : 1) : 0.3)
                    .opacity(showLogo ? 1 : 0)
                    .rotationEffect(.degrees(showLogo ? 0 : -20))
            }
            .frame(height: 320)

            PageText(
                title: "Find your rhythm",
                subtitle: "Small daily habits create big changes. Ritm helps you build them, one day at a time.",
                isActive: isActive
            )
            Spacer()
            Spacer()
        }
        .task(id: isActive) {
            guard isActive else {
                showLogo = false
                ripple = false
                beat = false
                return
            }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.6)) { showLogo = true }
            try? await Task.sleep(for: .milliseconds(500))
            ripple = true
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { beat = true }
        }
    }
}

// MARK: - Page 2: Build habits

private struct HabitsPage: View {
    let isActive: Bool

    @State private var checked = 0
    @State private var streak = 0

    private let samples: [(emoji: String, title: LocalizedStringKey, color: Color)] = [
        ("🚶", "Walk for 30 min daily", .pink),
        ("📚", "Read 10 pages", .orange),
        ("💧", "Drink 8 glasses of water", .blue),
    ]

    var body: some View {
        VStack(spacing: 30) {
            Spacer()
            VStack(spacing: 12) {
                ForEach(samples.indices, id: \.self) { index in
                    let sample = samples[index]
                    let isDone = checked > index
                    HStack(spacing: 12) {
                        Text(sample.emoji)
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .background(sample.color.opacity(0.18), in: Circle())
                        VStack(alignment: .leading, spacing: 6) {
                            Text(sample.title)
                                .font(.ritm(.subheadline))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            LinearProgressBar(progress: isDone ? 0.75 : 0.45, color: sample.color, height: 6)
                        }
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(isDone ? sample.color : Color.secondary.opacity(0.4))
                            .symbolEffect(.bounce, value: isDone)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .padding(14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .opacity(isActive ? 1 : 0)
                    .offset(x: isActive ? 0 : 60)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(isActive ? Double(index) * 0.12 : 0), value: isActive)
                }

                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(.orange)
                        .symbolEffect(.bounce, value: streak)
                    Text(streak, format: .number)
                        .contentTransition(.numericText())
                    Text("day streak")
                }
                .font(.ritm(.headline))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.white.opacity(0.2), in: Capsule())
                .padding(.top, 6)
                .opacity(streak > 0 ? 1 : 0)
                .scaleEffect(streak > 0 ? 1 : 0.6)
            }
            .padding(.horizontal, 28)
            .frame(height: 320)

            PageText(
                title: "Build habits that stick",
                subtitle: "Check in each day, watch your streaks grow, and earn badges along the way.",
                isActive: isActive
            )
            Spacer()
            Spacer()
        }
        .sensoryFeedback(.success, trigger: checked)
        .task(id: isActive) {
            guard isActive else {
                checked = 0
                streak = 0
                return
            }
            try? await Task.sleep(for: .milliseconds(700))
            for index in samples.indices {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { checked = index + 1 }
                try? await Task.sleep(for: .milliseconds(450))
            }
            for day in 1...7 {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { streak = day }
                try? await Task.sleep(for: .milliseconds(110))
            }
        }
    }
}

// MARK: - Page 3: Challenge friends

private struct FriendsPage: View {
    let isActive: Bool

    @State private var step = 0

    var body: some View {
        VStack(spacing: 30) {
            Spacer()
            VStack(spacing: 18) {
                HStack(alignment: .bottom, spacing: 16) {
                    player(name: String(localized: "Sara"), id: "onboarding-sara", score: 12, height: 110, isWinner: true)
                        .offset(x: step >= 1 ? 0 : -140)
                    Text("VS")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                        .scaleEffect(step >= 1 ? 1 : 0.2)
                        .padding(.bottom, 60)
                    player(name: String(localized: "Omar"), id: "onboarding-omar", score: 10, height: 85, isWinner: false)
                        .offset(x: step >= 1 ? 0 : 140)
                }
                .opacity(step >= 1 ? 1 : 0)

                HStack(spacing: 8) {
                    Text("🔥")
                    Text("Keep it up!")
                        .font(.ritm(.subheadline))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(LinearGradient(colors: [.orange, .red], startPoint: .leading, endPoint: .trailing), in: Capsule())
                .shadow(color: .orange.opacity(0.4), radius: 10, y: 4)
                .scaleEffect(step >= 4 ? 1 : 0.3)
                .opacity(step >= 4 ? 1 : 0)
            }
            .frame(height: 320)
            .animation(.spring(response: 0.6, dampingFraction: 0.7), value: step)

            PageText(
                title: "Better together",
                subtitle: "Challenge friends 1 vs 1 or as a group, cheer each other on, and see who keeps the rhythm.",
                isActive: isActive
            )
            Spacer()
            Spacer()
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: step)
        .task(id: isActive) {
            guard isActive else {
                step = 0
                return
            }
            for next in 1...4 {
                try? await Task.sleep(for: .milliseconds(next == 1 ? 350 : 550))
                guard !Task.isCancelled else { return }
                step = next
            }
        }
    }

    private func player(name: String, id: String, score: Int, height: CGFloat, isWinner: Bool) -> some View {
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                AvatarView(name: name, id: id, size: 64)
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                if isWinner {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                        .offset(y: step >= 3 ? -26 : -120)
                        .opacity(step >= 3 ? 1 : 0)
                        .symbolEffect(.bounce, value: step >= 3)
                }
            }
            Text(name)
                .font(.ritm(.subheadline))
                .foregroundStyle(.white)
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12, style: .continuous)
                    .fill(.white.opacity(isWinner ? 0.9 : 0.5))
                Text(score, format: .number)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.ritmAccent)
                    .padding(.top, 8)
                    .opacity(step >= 2 ? 1 : 0)
            }
            .frame(width: 80, height: step >= 2 ? height : 0)
            .clipped()
        }
    }
}

// MARK: - Page 4: First goals

private struct GoalPickPage: View {
    @Binding var selected: Set<UUID>
    @Binding var wantsReminder: Bool

    @State private var limitHit = 0
    private let maxGoals = 3
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Text("Pick your first goals")
                        .font(.ritm(.title, weight: .heavy, design: .rounded))
                    Text("Choose up to 3 to start with. You can change them anytime.")
                        .font(.subheadline.weight(.medium))
                        .opacity(0.9)
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.top, 8)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(GoalTemplate.onboarding) { template in
                        let isSelected = selected.contains(template.id)
                        Button {
                            toggle(template)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(template.emoji)
                                        .font(.title)
                                    Spacer()
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isSelected ? template.category.color : Color.white.opacity(0.6))
                                        .contentTransition(.symbolEffect(.replace))
                                }
                                Text(template.title)
                                    .font(.ritm(.subheadline))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
                                Text(template.targetDays.daysLabel)
                                    .font(.caption.weight(.semibold))
                                    .opacity(0.75)
                            }
                            .foregroundStyle(isSelected ? Color.primary : Color.white)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(isSelected ? AnyShapeStyle(Color(.systemBackground)) : AnyShapeStyle(Color.white.opacity(0.15)))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(isSelected ? template.category.color : Color.white.opacity(0.25), lineWidth: isSelected ? 2.5 : 1)
                            )
                            .scaleEffect(isSelected ? 1.02 : 1)
                        }
                        .buttonStyle(PressableButtonStyle(scale: 0.95))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }

                Toggle(isOn: $wantsReminder.animation()) {
                    Label {
                        Text("Remind me every day at 9:00 AM")
                            .font(.subheadline.weight(.semibold))
                    } icon: {
                        Image(systemName: "bell.badge.fill")
                    }
                }
                .tint(.mint)
                .foregroundStyle(.white)
                .padding(16)
                .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: selected)
        .sensoryFeedback(.warning, trigger: limitHit)
    }

    private func toggle(_ template: GoalTemplate) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            if selected.contains(template.id) {
                selected.remove(template.id)
            } else if selected.count < maxGoals {
                selected.insert(template.id)
            } else {
                limitHit += 1
            }
        }
    }
}

#if DEBUG
#Preview {
    OnboardingView()
        .modelContainer(PreviewData.container)
}
#endif
