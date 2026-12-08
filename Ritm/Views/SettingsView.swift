import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(NotificationManager.self) private var notifications
    @Environment(SessionStore.self) private var session
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var isDeleting = false
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = true
    @State private var isRestoring = false
    @State private var confirmRestore = false
    @State private var restoreResult: String?

    private var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale.current.localizedString(forLanguageCode: code)?.capitalized ?? code
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient.brand)
                            .frame(width: 64, height: 64)
                            .overlay(RitmLogo(height: 34))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Ritm")
                                .font(.ritm(.title3))
                            Text("Build your daily rhythm")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }

                if let user = session.user {
                    Section {
                        HStack(spacing: 14) {
                            AvatarView(name: user.name, id: user.id, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.name)
                                    .font(.ritm(.headline, weight: .semibold))
                                if session.isDemo {
                                    Text("Demo account")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                        NavigationLink {
                            ProfileView(userID: user.id)
                        } label: {
                            Label("My Profile", systemImage: "person.crop.circle.fill")
                        }
                        LabeledContent {
                            Text(user.email)
                        } label: {
                            Label("Email", systemImage: "envelope.fill")
                        }
                        LabeledContent {
                            Text(user.phone)
                        } label: {
                            Label("Phone", systemImage: "phone.fill")
                        }
                        LabeledContent {
                            Text(user.age, format: .number)
                        } label: {
                            Label("Age", systemImage: "birthday.cake.fill")
                        }
                        Button {
                            confirmSignOut = true
                        } label: {
                            Label("Log Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            if isDeleting {
                                ProgressView()
                            } else {
                                Label("Delete Account", systemImage: "person.crop.circle.badge.xmark")
                            }
                        }
                        .disabled(isDeleting)
                    } header: {
                        Text("Account")
                    }

                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: session.isBackingUp ? "arrow.triangle.2.circlepath.icloud.fill" : "checkmark.icloud.fill")
                                .font(.title2)
                                .foregroundStyle(Color.ritmAccent)
                                .symbolEffect(.pulse, isActive: session.isBackingUp)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Goals are backed up automatically")
                                    .font(.subheadline.weight(.semibold))
                                if session.isBackingUp {
                                    Text("Backing up…")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else if let date = session.lastBackupDate {
                                    Text("Last backup: \(date.formatted(.relative(presentation: .named)))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("Not backed up yet")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        Button {
                            Task { await session.backupGoals() }
                        } label: {
                            Label("Back Up Now", systemImage: "icloud.and.arrow.up.fill")
                        }
                        .disabled(session.isBackingUp || isRestoring)
                        Button {
                            confirmRestore = true
                        } label: {
                            if isRestoring {
                                ProgressView()
                            } else {
                                Label("Restore from Cloud", systemImage: "icloud.and.arrow.down.fill")
                            }
                        }
                        .disabled(session.isBackingUp || isRestoring)
                    } header: {
                        Text("Cloud Backup")
                    } footer: {
                        Text("Your personal goals and check-ins are saved to your account, so a new phone loses nothing. Restoring adds anything missing on this phone and never deletes.")
                    }
                }

                Section {
                    NavigationLink {
                        ThemePickerView()
                    } label: {
                        HStack {
                            Label("Theme", systemImage: "paintpalette.fill")
                            Spacer()
                            Text(ThemeStore.shared.theme.title)
                                .foregroundStyle(.secondary)
                            Circle()
                                .fill(LinearGradient.brand)
                                .frame(width: 22, height: 22)
                        }
                    }
                    .accessibilityIdentifier("themeRow")
                } header: {
                    Text("Appearance")
                }

                Section {
                    Button {
                        openAppSettings()
                    } label: {
                        HStack {
                            Label("App Language", systemImage: "globe")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(currentLanguageName)
                                .foregroundStyle(.secondary)
                            Image(systemName: "arrow.up.forward.app")
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Language")
                } footer: {
                    Text("Choose English or العربية for Ritm in the iOS Settings app. In Arabic, the whole app switches to a right-to-left layout.")
                }

                Section {
                    HStack {
                        Label("Reminders", systemImage: "bell.badge.fill")
                        Spacer()
                        if notifications.isAuthorized {
                            Text("Allowed").foregroundStyle(.green)
                        } else if notifications.isDenied {
                            Text("Off").foregroundStyle(.orange)
                        } else {
                            Text("Not set up").foregroundStyle(.secondary)
                        }
                    }
                    if notifications.isDenied {
                        Button("Turn On in Settings") { notifications.openSystemSettings() }
                    }
                } header: {
                    Text("Notifications")
                }

                Section {
                    HStack {
                        Label("Widgets", systemImage: "square.grid.2x2.fill")
                        Spacer()
                        if SharedStore.isUsingAppGroup {
                            Text("Connected").foregroundStyle(.green)
                        } else {
                            Text("Not connected").foregroundStyle(.orange)
                        }
                    }
                    LabeledContent("Version", value: appVersion)
                    Button {
                        dismiss()
                        hasCompletedOnboarding = false
                    } label: {
                        Label("Replay Intro", systemImage: "play.circle.fill")
                    }
                } header: {
                    Text("About")
                } footer: {
                    if !SharedStore.isUsingAppGroup {
                        Text("Widgets need the App Group capability. See the README for the one-time setup in Xcode.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("settingsDone")
                }
            }
            .task { await notifications.refreshAuthorizationStatus() }
            .confirmationDialog("Log out of Ritm?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Log Out", role: .destructive) {
                    dismiss()
                    session.signOut()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your personal goals stay on this device.")
            }
            .confirmationDialog("Restore goals from the cloud?", isPresented: $confirmRestore, titleVisibility: .visible) {
                Button("Restore") { restore() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Goals and check-ins saved to your account are added to this phone. Nothing here is deleted.")
            }
            .alert("Restore Complete", isPresented: Binding(get: { restoreResult != nil }, set: { if !$0 { restoreResult = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreResult ?? "")
            }
            .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Account", role: .destructive) { deleteAccount() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes your Ritm account, profile and friendships. This can't be undone.")
            }
        }
    }

    private func restore() {
        isRestoring = true
        Task {
            if let changed = await session.restoreGoals() {
                restoreResult = changed == 0
                    ? String(localized: "Everything is already up to date on this phone.")
                    : String(localized: "Restored \(changed) goals from your account.")
            }
            isRestoring = false
        }
    }

    private func deleteAccount() {
        isDeleting = true
        Task {
            do {
                try await session.deleteAccount()
                dismiss()
            } catch {
                session.errorMessage = error.localizedDescription
            }
            isDeleting = false
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
