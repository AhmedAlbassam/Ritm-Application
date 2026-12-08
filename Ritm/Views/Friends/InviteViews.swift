import SwiftUI

/// Shown when Ritm is opened from an invite link: preview, then accept in one tap.
struct InviteSheet: View {
    let incoming: IncomingInvite

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var invite: Invite?
    @State private var errorMessage: String?
    @State private var isAccepting = false
    @State private var accepted = false
    @State private var confetti = 0

    var body: some View {
        ZStack {
            LinearGradient.brand.ignoresSafeArea()
            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
                .opacity(accepted ? 1 : 0)

            VStack(spacing: 22) {
                Spacer(minLength: 10)
                if let invite {
                    content(invite)
                } else if let errorMessage {
                    VStack(spacing: 14) {
                        Image(systemName: "link.badge.plus")
                            .font(.system(size: 50))
                        Text(errorMessage)
                            .font(.ritm(.title3))
                            .multilineTextAlignment(.center)
                        closeButton
                    }
                    .foregroundStyle(.white)
                } else {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.4)
                }
                Spacer(minLength: 10)
            }
            .padding(24)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: invite)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: accepted)
        .sensoryFeedback(.success, trigger: accepted)
        .task(id: incoming.code) {
            do {
                invite = try await session.fetchInvite(code: incoming.code)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private func content(_ invite: Invite) -> some View {
        VStack(spacing: 18) {
            AvatarView(name: invite.ownerName, id: invite.ownerID, size: 96)
                .overlay(Circle().strokeBorder(.white, lineWidth: 4))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                .overlay(alignment: .bottomTrailing) {
                    if accepted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(.white, .green)
                            .background(Circle().fill(.white))
                            .transition(.scale)
                    }
                }

            if accepted {
                switch invite.kind {
                case .friend:
                    Text("You're now friends with \(invite.ownerName)! 🎉")
                case .challenge:
                    Text("You joined the challenge! 🎉")
                }
            } else {
                switch invite.kind {
                case .friend:
                    Text("\(invite.ownerName) invited you to be friends on Ritm")
                case .challenge:
                    Text("\(invite.ownerName) invited you to a challenge")
                }
            }
        }
        .font(.ritm(.title2))
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)

        if invite.kind == .challenge, let title = invite.challengeTitle {
            let category = invite.challengeCategory ?? .personal
            HStack(spacing: 14) {
                Image(systemName: category.icon)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(category.color.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.ritm(.headline))
                    HStack(spacing: 6) {
                        Label(ChallengeType.group.title, systemImage: ChallengeType.group.icon)
                        if let days = invite.challengeDays {
                            Text("·")
                            Text(days.daysLabel)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }

        if accepted {
            closeButton
        } else {
            Button(action: accept) {
                ZStack {
                    if isAccepting {
                        ProgressView().tint(Color.ritmAccent)
                    } else if invite.kind == .friend {
                        Label("Add Friend", systemImage: "person.badge.plus")
                    } else {
                        Label("Join Challenge", systemImage: "flag.checkered")
                    }
                }
                .font(.ritm(.headline))
                .foregroundStyle(Color.ritmAccent)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(.white, in: Capsule())
            }
            .buttonStyle(PressableButtonStyle(scale: 0.97))
            .disabled(isAccepting)

            Button("Not now") { dismiss() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
        }
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Text("Done")
                .font(.ritm(.headline))
                .foregroundStyle(Color.ritmAccent)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(.white, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.97))
    }

    private func accept() {
        guard let invite else { return }
        isAccepting = true
        Task {
            do {
                try await session.acceptInvite(invite)
                accepted = true
                confetti += 1
            } catch BackendError.alreadyFriends {
                accepted = true
            } catch {
                errorMessage = error.localizedDescription
                self.invite = nil
            }
            isAccepting = false
        }
    }
}

/// "Invite with a link" card: WhatsApp and the system share sheet.
struct InviteShareCard: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    /// Creates (or reuses) the link. Called when the card first appears.
    let makeLink: () async -> URL?
    /// Builds the message around the link.
    let message: (URL) -> String

    @Environment(\.openURL) private var openURL
    @State private var link: URL?
    @State private var isLoading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "link")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient.brand, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.ritm(.headline))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            AdaptiveStack(spacing: 10) {
                Button {
                    guard let link, let url = whatsAppURL(for: link) else { return }
                    openURL(url)
                } label: {
                    Label("WhatsApp", systemImage: "message.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(red: 0.15, green: 0.73, blue: 0.40), in: Capsule())
                }
                .buttonStyle(.borderless)

                Group {
                    if let link {
                        ShareLink(item: link, message: Text(message(link))) {
                            shareLabel
                        }
                    } else {
                        shareLabel.opacity(0.5)
                    }
                }
                .buttonStyle(.borderless)
            }
            .disabled(link == nil)
            .overlay {
                if isLoading { ProgressView() }
            }
        }
        .padding(16)
        .cardStyle(cornerRadius: 20)
        .task {
            if link == nil {
                link = await makeLink()
            }
            isLoading = false
        }
    }

    private var shareLabel: some View {
        Label("Share", systemImage: "square.and.arrow.up")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.ritmAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.ritmAccent.opacity(0.12), in: Capsule())
    }

    /// wa.me works whether or not WhatsApp is installed (it falls back to the web).
    private func whatsAppURL(for link: URL) -> URL? {
        var components = URLComponents(string: "https://wa.me/")
        components?.queryItems = [URLQueryItem(name: "text", value: message(link))]
        return components?.url
    }
}
