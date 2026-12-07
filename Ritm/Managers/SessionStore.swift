import Foundation
import Observation
import SwiftData
import UIKit

/// Who's logged in, plus the cached friends and challenges for the social tabs.
@MainActor
@Observable
final class SessionStore {
    static let shared = SessionStore()

    enum Phase: Equatable {
        case loading
        case signedOut
        case signedIn(UserProfile)
    }

    private(set) var phase: Phase = .loading
    private(set) var friends: [Friend] = []
    private(set) var incomingRequests: [FriendRequest] = []
    private(set) var outgoingRequests: [FriendRequest] = []
    private(set) var challenges: [Challenge] = []
    /// Public profiles of you, your friends, requesters and challenge members.
    private(set) var profiles: [String: PublicProfile] = [:]
    /// Decoded profile photos, keyed by user ID.
    private(set) var photoImages: [String: UIImage] = [:]
    private(set) var isRefreshing = false
    var errorMessage: String?
    /// Set right after login/sign-up to show a welcome banner.
    var welcomeName: String?

    /// An invite link the app was opened with; shown once someone is signed in.
    var pendingInvite: IncomingInvite?

    // Cloud backup state
    private(set) var isBackingUp = false
    private(set) var lastBackupDate: Date? = UserDefaults.standard.object(forKey: "lastGoalBackup") as? Date

    @ObservationIgnored private var backend: SocialBackend?
    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var backupTask: Task<Void, Never>?
    @ObservationIgnored private var isRestoring = false
    @ObservationIgnored private let modeKey = "sessionMode"

    var user: UserProfile? {
        if case .signedIn(let user) = phase { return user }
        return nil
    }

    var isDemo: Bool { backend?.isDemo ?? false }

    /// Whether real online accounts are available (Firebase is configured).
    var isOnlineAvailable: Bool { FirebaseSetup.isReady }

    // MARK: Lifecycle

    func restore() async {
        guard phase == .loading else { return }
        let mode = UserDefaults.standard.string(forKey: modeKey)
        #if DEBUG
        if mode == "demo" {
            let demo = DemoBackend()
            backend = demo
            if let profile = await demo.restoreSession() {
                phase = .signedIn(profile)
                await refresh()
                await syncGoalsOnLaunch()
                return
            }
        }
        #endif
        if mode == "online", let online = makeOnlineBackend(), let profile = await online.restoreSession() {
            backend = online
            phase = .signedIn(profile)
            await refresh()
            await syncGoalsOnLaunch()
            return
        }
        phase = .signedOut
    }

    func signIn(email: String, password: String) async throws {
        guard let online = makeOnlineBackend() else { throw BackendError.notConfigured }
        let profile = try await online.signIn(email: email, password: password)
        finishLogin(backend: online, profile: profile, mode: "online")
        await refresh()
        await syncGoalsAfterLogin()
    }

    func signUp(_ data: SignUpData) async throws {
        guard let online = makeOnlineBackend() else { throw BackendError.notConfigured }
        let profile = try await online.signUp(data)
        finishLogin(backend: online, profile: profile, mode: "online")
        await refresh()
        await syncGoalsAfterLogin()
    }

    func sendPasswordReset(email: String) async throws {
        guard let online = makeOnlineBackend() else { throw BackendError.notConfigured }
        try await online.sendPasswordReset(email: email)
    }

    #if DEBUG
    /// Developer-only: log in as "admin" with sample data. Not compiled into release builds.
    func signInAsDemoAdmin() async {
        let demo = DemoBackend()
        guard let profile = try? await demo.signIn(email: "admin", password: "") else { return }
        finishLogin(backend: demo, profile: profile, mode: "demo")
        await refresh()
        await syncGoalsAfterLogin()
    }
    #endif

    func signOut() {
        try? backend?.signOut()
        reset()
    }

    func deleteAccount() async throws {
        try await backend?.deleteAccount()
        try? backend?.signOut()
        reset()
    }

    private func finishLogin(backend: SocialBackend, profile: UserProfile, mode: String) {
        self.backend = backend
        UserDefaults.standard.set(mode, forKey: modeKey)
        welcomeName = profile.name
        phase = .signedIn(profile)
    }

    private func reset() {
        UserDefaults.standard.removeObject(forKey: modeKey)
        backend = nil
        friends = []
        incomingRequests = []
        outgoingRequests = []
        challenges = []
        profiles = [:]
        photoImages = [:]
        phase = .signedOut
    }

    private func makeOnlineBackend() -> SocialBackend? {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore) && canImport(FirebaseCore)
        return FirebaseSetup.isReady ? FirebaseBackend() : nil
        #else
        return nil
        #endif
    }

    // MARK: Data

    func refresh() async {
        guard let backend, user != nil else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let friends = try await backend.fetchFriends()
            let requests = try await backend.fetchFriendRequests()
            let challenges = try await backend.fetchChallenges()
            self.friends = friends
            incomingRequests = requests.incoming
            outgoingRequests = requests.outgoing
            self.challenges = challenges
        } catch {
            errorMessage = error.localizedDescription
        }
        await refreshProfiles()
    }

    /// Profiles are a nice-to-have, so failures here are silent.
    private func refreshProfiles() async {
        guard let backend, let me = user?.id else { return }
        var ids = Set([me])
        ids.formUnion(friends.map(\.id))
        ids.formUnion(incomingRequests.map(\.fromID))
        ids.formUnion(outgoingRequests.map(\.toID))
        ids.formUnion(challenges.flatMap { $0.members.map(\.id) })
        guard let fetched = try? await backend.fetchPublicProfiles(ids: Array(ids)) else { return }
        profiles = Dictionary(fetched.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        photoImages = profiles.compactMapValues { $0.photo.flatMap(UIImage.init(data:)) }
    }

    func profile(for id: String) -> PublicProfile? { profiles[id] }

    var myProfile: PublicProfile? {
        guard let user else { return nil }
        return profiles[user.id] ?? PublicProfile(id: user.id, name: user.name)
    }

    func updateProfile(_ update: ProfileUpdate) async -> Bool {
        await perform { try await $0.updateMyProfile(update) }
    }

    /// Runs an action, then refreshes. Errors are shown in an alert.
    @discardableResult
    func perform(_ action: (SocialBackend) async throws -> Void) async -> Bool {
        guard let backend else { return false }
        do {
            try await action(backend)
            await refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func findUser(emailOrPhone: String) async throws -> PublicProfile? {
        guard let backend else { throw BackendError.notSignedIn }
        return try await backend.findUser(emailOrPhone: emailOrPhone)
    }

    func createChallenge(_ draft: ChallengeDraft) async -> Challenge? {
        guard let backend else { return nil }
        do {
            let challenge = try await backend.createChallenge(draft, friends: friends)
            await refresh()
            return challenge
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Updates the local copy immediately so the check-in feels instant, then syncs.
    func setCheckIn(_ challenge: Challenge, done: Bool) async {
        guard let me = user?.id, let index = challenges.firstIndex(where: { $0.id == challenge.id }),
              let memberIndex = challenges[index].members.firstIndex(where: { $0.id == me })
        else { return }
        let key = DayKey.string(from: .now)
        if done {
            challenges[index].members[memberIndex].checkIns.insert(key)
        } else {
            challenges[index].members[memberIndex].checkIns.remove(key)
        }
        await perform { try await $0.setCheckIn(challenge, day: .now, done: done) }
    }

    // MARK: Invite links

    /// Called for every URL the app is opened with.
    func handleIncomingURL(_ url: URL) {
        guard let invite = IncomingInvite(url: url) else { return }
        pendingInvite = invite
    }

    func fetchInvite(code: String) async throws -> Invite {
        guard let backend else { throw BackendError.notSignedIn }
        return try await backend.fetchInvite(code: code)
    }

    func acceptInvite(_ invite: Invite) async throws {
        guard let backend else { throw BackendError.notSignedIn }
        try await backend.acceptInvite(invite)
        await refresh()
    }

    func friendInviteLink() async -> URL? {
        guard let backend, let user else { return nil }
        guard let code = try? await backend.friendInviteCode() else { return nil }
        return InviteLinkBuilder.url(kind: .friend, code: code, name: user.name)
    }

    func challengeInviteLink(for challenge: Challenge) async -> URL? {
        guard let backend, let user else { return nil }
        do {
            let code = try await backend.challengeInviteCode(for: challenge)
            return InviteLinkBuilder.url(kind: .challenge, code: code, name: user.name, title: challenge.title)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: Cloud backup of personal goals

    /// Gives the session access to the personal goals database.
    func attach(_ container: ModelContainer) {
        self.container = container
    }

    /// Backs up a few seconds after the last change, so bursts of edits upload once.
    func scheduleGoalBackup() {
        guard user != nil, !isRestoring else { return }
        backupTask?.cancel()
        backupTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await backupGoals(showErrors: false)
        }
    }

    @discardableResult
    func backupGoals(showErrors: Bool = true) async -> Bool {
        guard let backend, let context = container?.mainContext, !isRestoring else { return false }
        isBackingUp = true
        defer { isBackingUp = false }
        let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
        do {
            try await backend.replaceGoalBackups(with: goals.map(GoalBackup.init))
            lastBackupDate = .now
            UserDefaults.standard.set(lastBackupDate, forKey: "lastGoalBackup")
            return true
        } catch {
            if showErrors { errorMessage = error.localizedDescription }
            return false
        }
    }

    /// Merges the cloud copy into this device: adds missing goals and missing check-ins.
    /// Nothing on the device is deleted. Returns the number of goals added or updated.
    @discardableResult
    func restoreGoals(showErrors: Bool = true) async -> Int? {
        guard let backend, let context = container?.mainContext else { return nil }
        isRestoring = true
        defer { isRestoring = false }
        do {
            let backups = try await backend.fetchGoalBackups()
            let local = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
            let byID = Dictionary(local.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
            var changed = 0
            for backup in backups {
                if let goal = byID[backup.id] {
                    if backup.addMissingCheckIns(to: goal) > 0 { changed += 1 }
                } else {
                    backup.restore(into: context)
                    changed += 1
                }
            }
            if changed > 0 {
                try? context.save()
                AppEvents.goalsDidChange(in: context)
                let all = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
                await NotificationManager.shared.syncReminders(for: all)
            }
            return changed
        } catch {
            if showErrors { errorMessage = error.localizedDescription }
            return nil
        }
    }

    /// After logging in: bring back goals from the account, then upload the merged result.
    private func syncGoalsAfterLogin() async {
        await restoreGoals(showErrors: false)
        await backupGoals(showErrors: false)
    }

    /// On launch with a saved session: restore only if this device has no goals (e.g. a reinstall).
    private func syncGoalsOnLaunch() async {
        guard let context = container?.mainContext else { return }
        let count = (try? context.fetchCount(FetchDescriptor<Goal>())) ?? 0
        if count == 0 {
            await restoreGoals(showErrors: false)
        }
        await backupGoals(showErrors: false)
    }

    // MARK: Chat

    func messages(in challenge: Challenge) -> AsyncThrowingStream<[ChatMessage], Error> {
        guard let backend else { return AsyncThrowingStream { $0.finish() } }
        return backend.messages(in: challenge)
    }

    @discardableResult
    func sendMessage(in challenge: Challenge, text: String, cheer: Cheer? = nil) async -> Bool {
        guard let backend else { return false }
        do {
            try await backend.sendMessage(in: challenge, text: text, cheer: cheer)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteMessage(_ message: ChatMessage, in challenge: Challenge) async {
        do {
            try await backend?.deleteMessage(message, in: challenge)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func challenge(id: String) -> Challenge? {
        challenges.first { $0.id == id }
    }
}
