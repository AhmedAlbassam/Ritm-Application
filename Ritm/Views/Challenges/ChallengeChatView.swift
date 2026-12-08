import SwiftUI
import UIKit

/// Remembers when each challenge chat was last opened, for the "new" dot.
enum ChatReadTracker {
    private static func key(_ challengeID: String) -> String { "chatSeen.\(challengeID)" }

    static func markSeen(_ challengeID: String, at date: Date = .now) {
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: key(challengeID))
    }

    static func lastSeen(_ challengeID: String) -> Date {
        Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: key(challengeID)))
    }

    static func hasUnread(_ messages: [ChatMessage], challengeID: String, meID: String) -> Bool {
        let seen = lastSeen(challengeID)
        return messages.contains { $0.senderID != meID && $0.createdAt > seen }
    }
}

/// Live team chat for a challenge, with one-tap cheers.
struct ChallengeChatView: View {
    let challenge: Challenge

    @Environment(SessionStore.self) private var session
    @FocusState private var isInputFocused: Bool
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var isSending = false
    @State private var bursts: [CheerBurst] = []
    @State private var hasLoaded = false

    private var meID: String { session.user?.id ?? "" }
    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    struct CheerBurst: Identifiable {
        let id = UUID()
        let emoji: String
        let xOffset: CGFloat
    }

    var body: some View {
        VStack(spacing: 0) {
            messageList
            composer
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .overlay(alignment: .bottom) { burstLayer }
        .navigationTitle("Team Chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text("Team Chat")
                        .font(.ritm(.headline, weight: .semibold))
                    Text(challenge.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                MemberStack(members: challenge.joinedMembers, size: 26)
            }
        }
        .task(id: challenge.id) {
            do {
                for try await update in session.messages(in: challenge) {
                    messages = update
                    hasLoaded = true
                    ChatReadTracker.markSeen(challenge.id)
                }
            } catch {
                hasLoaded = true
                session.errorMessage = error.localizedDescription
            }
        }
        .onDisappear { ChatReadTracker.markSeen(challenge.id) }
    }

    // MARK: Messages

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if hasLoaded && messages.isEmpty {
                        emptyState
                    }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        let previous = index > 0 ? messages[index - 1] : nil
                        if previous.map({ !Calendar.current.isDate($0.createdAt, inSameDayAs: message.createdAt) }) ?? true {
                            DateDivider(date: message.createdAt)
                        }
                        MessageRow(
                            message: message,
                            isMine: message.senderID == meID,
                            showsSender: challenge.type == .group && previous?.senderID != message.senderID,
                            color: challenge.category.color,
                            onDelete: { delete(message) }
                        )
                        .id(message.id)
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: message.senderID == meID ? .bottomTrailing : .bottomLeading)),
                            removal: .opacity
                        ))
                    }
                    Color.clear.frame(height: 4).id("bottom")
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: messages.map(\.id))
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .onChange(of: messages.last?.id) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: isInputFocused) { _, focused in
                if focused {
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("👋")
                .font(.system(size: 54))
            Text("Say hi to your team!")
                .font(.ritm(.headline, weight: .semibold))
            Text("Send a cheer below or write a message to get things going.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 60)
        .padding(.horizontal, 30)
    }

    // MARK: Composer

    private var composer: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Cheer.allCases) { cheer in
                        Button {
                            sendCheer(cheer)
                        } label: {
                            HStack(spacing: 5) {
                                Text(cheer.emoji)
                                Text(cheer.text)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                LinearGradient(colors: cheer.colors.map { $0.opacity(0.18) }, startPoint: .leading, endPoint: .trailing),
                                in: Capsule()
                            )
                            .overlay(Capsule().strokeBorder((cheer.colors.first ?? .orange).opacity(0.35), lineWidth: 1))
                            .foregroundStyle(.primary)
                        }
                        .buttonStyle(PressableButtonStyle(scale: 0.92))
                        .disabled(isSending)
                    }
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.hidden)

            HStack(alignment: .bottom, spacing: 10) {
                TextField("Message", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($isInputFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if draft.count > ChatMessage.textLimit - 40 {
                            Text("\(ChatMessage.textLimit - draft.count)")
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(draft.count >= ChatMessage.textLimit ? Color.red : Color.secondary)
                                .padding(6)
                        }
                    }
                    .onChange(of: draft) { _, newValue in
                        if newValue.count > ChatMessage.textLimit {
                            draft = String(newValue.prefix(ChatMessage.textLimit))
                        }
                    }

                Button(action: sendText) {
                    Image(systemName: "arrow.up")
                        .font(.ritm(.headline))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(LinearGradient.brand).opacity(trimmedDraft.isEmpty ? 0.35 : 1))
                        .scaleEffect(trimmedDraft.isEmpty ? 0.9 : 1)
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(trimmedDraft.isEmpty || isSending)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: trimmedDraft.isEmpty)
                .accessibilityLabel(Text("Send"))
            }
            .padding(.horizontal, 12)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
    }

    // MARK: Cheer burst

    private var burstLayer: some View {
        ZStack {
            ForEach(bursts) { burst in
                FloatingEmoji(emoji: burst.emoji, xOffset: burst.xOffset)
            }
        }
        .padding(.bottom, 120)
        .allowsHitTesting(false)
    }

    // MARK: Actions

    private func sendText() {
        let text = trimmedDraft
        guard !text.isEmpty, !isSending else { return }
        draft = ""
        isSending = true
        Task {
            if !(await session.sendMessage(in: challenge, text: text)) {
                draft = text
            }
            isSending = false
        }
    }

    private func sendCheer(_ cheer: Cheer) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let newBursts = (0..<7).map { _ in CheerBurst(emoji: cheer.emoji, xOffset: .random(in: -120...120)) }
        bursts.append(contentsOf: newBursts)
        Task {
            await session.sendMessage(in: challenge, text: "", cheer: cheer)
            try? await Task.sleep(for: .seconds(1.6))
            bursts.removeAll { burst in newBursts.contains { $0.id == burst.id } }
        }
    }

    private func delete(_ message: ChatMessage) {
        Task { await session.deleteMessage(message, in: challenge) }
    }
}

// MARK: - Pieces

private struct MessageRow: View {
    let message: ChatMessage
    let isMine: Bool
    let showsSender: Bool
    let color: Color
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMine { Spacer(minLength: 50) }

            if !isMine {
                AvatarView(name: message.senderName, id: message.senderID, size: 30)
                    .opacity(showsSender ? 1 : 0)
            }

            VStack(alignment: isMine ? .trailing : .leading, spacing: 3) {
                if showsSender && !isMine {
                    Text(message.senderName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                }

                Group {
                    if let cheer = message.cheer {
                        CheerBubble(cheer: cheer)
                    } else {
                        Text(message.text)
                            .font(.body)
                            .foregroundStyle(isMine ? Color.white : Color.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                isMine ? AnyShapeStyle(LinearGradient.brand) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                            )
                    }
                }
                .contextMenu {
                    Button {
                        UIPasteboard.general.string = message.displayText
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    if isMine {
                        Button(role: .destructive, action: onDelete) {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }

                Text(message.createdAt, format: .dateTime.hour().minute())
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
            }

            if !isMine { Spacer(minLength: 50) }
        }
        .padding(.top, showsSender ? 6 : 0)
        .accessibilityElement(children: .combine)
    }
}

/// A preset cheer shown as a big colorful card.
private struct CheerBubble: View {
    let cheer: Cheer
    @State private var popped = false

    var body: some View {
        HStack(spacing: 10) {
            Text(cheer.emoji)
                .font(.system(size: 34))
                .scaleEffect(popped ? 1 : 0.4)
                .rotationEffect(.degrees(popped ? 0 : -30))
            Text(cheer.text)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            LinearGradient(colors: cheer.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .shadow(color: (cheer.colors.first ?? .orange).opacity(0.35), radius: 8, y: 4)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.5).delay(0.05)) { popped = true }
        }
    }
}

private struct DateDivider: View {
    let date: Date

    private var label: String {
        if Calendar.current.isDateInToday(date) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(date) { return String(localized: "Yesterday") }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .padding(.vertical, 8)
    }
}

/// An emoji that floats up and fades out when a cheer is sent.
private struct FloatingEmoji: View {
    let emoji: String
    let xOffset: CGFloat
    @State private var rise = false
    // Picked once so they don't change while animating.
    @State private var size = CGFloat.random(in: 28...44)
    @State private var height = CGFloat.random(in: 260...420)
    @State private var duration = Double.random(in: 1.0...1.5)
    @State private var delay = Double.random(in: 0...0.2)

    var body: some View {
        Text(emoji)
            .font(.system(size: size))
            .offset(x: xOffset, y: rise ? -height : 0)
            .scaleEffect(rise ? 1.2 : 0.4)
            .opacity(rise ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: duration).delay(delay)) { rise = true }
            }
    }
}

/// Entry point shown on the challenge page: latest message + "new" dot.
struct TeamChatCard: View {
    let challenge: Challenge

    @Environment(SessionStore.self) private var session
    @State private var latest: ChatMessage?
    @State private var hasUnread = false

    var body: some View {
        NavigationLink {
            ChallengeChatView(challenge: challenge)
        } label: {
            HStack(spacing: 14) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(LinearGradient.brand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    if hasUnread {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2))
                            .offset(x: 5, y: -5)
                            .transition(.scale)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Team Chat")
                            .font(.ritm(.headline, weight: .semibold))
                            .foregroundStyle(.primary)
                        if hasUnread {
                            Text("New")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.red, in: Capsule())
                        }
                    }
                    if let latest {
                        Text("\(latest.senderID == session.user?.id ? String(localized: "You") : latest.senderName): \(latest.displayText)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Send cheers and messages to your team")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .padding(16)
            .cardStyle(cornerRadius: 22)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("teamChatCard")
        .animation(.spring, value: hasUnread)
        .task(id: challenge.id) {
            do {
                for try await messages in session.messages(in: challenge) {
                    latest = messages.last
                    hasUnread = ChatReadTracker.hasUnread(messages, challengeID: challenge.id, meID: session.user?.id ?? "")
                }
            } catch {
                // The chat screen shows errors; the preview just stays empty.
            }
        }
        .onAppear {
            // Coming back from the chat: clear the dot.
            if let latest, latest.createdAt <= ChatReadTracker.lastSeen(challenge.id) {
                hasUnread = false
            }
        }
    }
}
