import Foundation

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore) && canImport(FirebaseCore)
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore

enum FirebaseSetup {
    /// True when GoogleService-Info.plist was added to the app (see README).
    static var hasConfigFile: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    static func configureIfPossible() {
        guard hasConfigFile, FirebaseApp.app() == nil else { return }
        FirebaseApp.configure()
    }

    static var isReady: Bool { FirebaseApp.app() != nil }
}

/// Firestore layout:
/// - users/{uid}                 private profile (name, email, phone, age) — readable by the owner only
/// - publicProfiles/{uid}        name + hashed email/phone, used to find friends
/// - friendRequests/{id}         fromID, toID, names, status
/// - friendships/{uidA_uidB}     members [uidA, uidB], names {uid: name}
/// - challenges/{id}             details, memberIds, members {uid: {name, state}}, progress {uid: [dayKeys]}
@MainActor
final class FirebaseBackend: SocialBackend {
    let isDemo = false

    private var db: Firestore { Firestore.firestore() }

    private var uid: String {
        get throws {
            guard let uid = Auth.auth().currentUser?.uid else { throw BackendError.notSignedIn }
            return uid
        }
    }

    private var myName = ""

    // MARK: Account

    func restoreSession() async -> UserProfile? {
        guard let user = Auth.auth().currentUser else { return nil }
        return try? await loadProfile(uid: user.uid)
    }

    func signUp(_ data: SignUpData) async throws -> UserProfile {
        do {
            let email = data.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let result = try await Auth.auth().createUser(withEmail: email, password: data.password)
            let name = data.name.trimmingCharacters(in: .whitespacesAndNewlines)

            let change = result.user.createProfileChangeRequest()
            change.displayName = name
            try? await change.commitChanges()

            let profile = UserProfile(
                id: result.user.uid,
                name: name,
                email: email,
                phone: data.phone.trimmingCharacters(in: .whitespacesAndNewlines),
                age: Int(data.age) ?? 0,
                createdAt: .now
            )

            let batch = db.batch()
            batch.setData([
                "name": profile.name,
                "email": profile.email,
                "phone": profile.phone,
                "age": profile.age,
                "createdAt": Timestamp(date: profile.createdAt),
            ], forDocument: db.collection("users").document(profile.id))
            batch.setData([
                "name": profile.name,
                "emailHash": ContactHash.email(profile.email),
                "phoneHash": ContactHash.phone(profile.phone),
            ], forDocument: db.collection("publicProfiles").document(profile.id))
            try await batch.commit()

            myName = profile.name
            return profile
        } catch {
            throw Self.map(error)
        }
    }

    func signIn(email: String, password: String) async throws -> UserProfile {
        do {
            let result = try await Auth.auth().signIn(
                withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                password: password
            )
            return try await loadProfile(uid: result.user.uid)
        } catch {
            throw Self.map(error)
        }
    }

    func sendPasswordReset(email: String) async throws {
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            throw Self.map(error)
        }
    }

    func signOut() throws {
        try Auth.auth().signOut()
        myName = ""
    }

    func deleteAccount() async throws {
        guard let user = Auth.auth().currentUser else { throw BackendError.notSignedIn }
        do {
            let uid = user.uid
            let batch = db.batch()
            batch.deleteDocument(db.collection("users").document(uid))
            batch.deleteDocument(db.collection("publicProfiles").document(uid))
            for doc in try await db.collection("friendships").whereField("members", arrayContains: uid).getDocuments().documents {
                batch.deleteDocument(doc.reference)
            }
            try await batch.commit()
            try await user.delete()
        } catch {
            throw Self.map(error)
        }
    }

    private func loadProfile(uid: String) async throws -> UserProfile {
        let snapshot = try await db.collection("users").document(uid).getDocument()
        let data = snapshot.data() ?? [:]
        let fallbackName = Auth.auth().currentUser?.displayName ?? ""
        let profile = UserProfile(
            id: uid,
            name: data["name"] as? String ?? fallbackName,
            email: data["email"] as? String ?? Auth.auth().currentUser?.email ?? "",
            phone: data["phone"] as? String ?? "",
            age: data["age"] as? Int ?? 0,
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? .now
        )
        myName = profile.name
        return profile
    }

    // MARK: Profiles

    func fetchPublicProfiles(ids: [String]) async throws -> [PublicProfile] {
        let unique = Array(Set(ids))
        var result: [PublicProfile] = []
        // Firestore allows up to 30 values in an `in` query.
        for start in stride(from: 0, to: unique.count, by: 30) {
            let chunk = Array(unique[start..<min(start + 30, unique.count)])
            let docs = try await db.collection("publicProfiles")
                .whereField(FieldPath.documentID(), in: chunk)
                .getDocuments()
                .documents
            result += docs.map(Self.publicProfile)
        }
        return result
    }

    func updateMyProfile(_ update: ProfileUpdate) async throws {
        let me = try uid
        var fields: [String: Any] = [
            "bio": String(update.bio.prefix(PublicProfile.bioLimit)),
            "favoriteHabit": update.favoriteHabit,
            "favoriteCategory": update.favoriteCategory?.rawValue ?? "",
            "showcase": Array(update.showcase.prefix(PublicProfile.showcaseLimit)),
        ]
        switch update.photo {
        case .keep: break
        case .remove: fields["photo"] = FieldValue.delete()
        case .set(let data): fields["photo"] = data
        }
        do {
            try await db.collection("publicProfiles").document(me).setData(fields, merge: true)
        } catch {
            throw Self.map(error)
        }
    }

    // MARK: Friends

    func findUser(emailOrPhone: String) async throws -> PublicProfile? {
        let me = try uid
        let query = emailOrPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let isEmail = query.contains("@")
        let field = isEmail ? "emailHash" : "phoneHash"
        let hash = isEmail ? ContactHash.email(query) : ContactHash.phone(query)

        do {
            let docs = try await db.collection("publicProfiles").whereField(field, isEqualTo: hash).limit(to: 1).getDocuments().documents
            guard let doc = docs.first else { return nil }
            if doc.documentID == me { throw BackendError.cannotAddYourself }
            return Self.publicProfile(doc)
        } catch let error as BackendError {
            throw error
        } catch {
            throw Self.map(error)
        }
    }

    func fetchFriends() async throws -> [Friend] {
        let me = try uid
        let docs = try await db.collection("friendships").whereField("members", arrayContains: me).getDocuments().documents
        return docs.compactMap { doc in
            let data = doc.data()
            guard let members = data["members"] as? [String],
                  let other = members.first(where: { $0 != me }) else { return nil }
            let names = data["names"] as? [String: String] ?? [:]
            return Friend(id: other, name: names[other] ?? "", since: (data["since"] as? Timestamp)?.dateValue() ?? .now)
        }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    func fetchFriendRequests() async throws -> (incoming: [FriendRequest], outgoing: [FriendRequest]) {
        let me = try uid
        let requests = db.collection("friendRequests")
        let incomingDocs = try await requests.whereField("toID", isEqualTo: me).whereField("status", isEqualTo: "pending").getDocuments()
        let outgoingDocs = try await requests.whereField("fromID", isEqualTo: me).whereField("status", isEqualTo: "pending").getDocuments()
        let incoming = incomingDocs.documents.compactMap(Self.request)
        let outgoing = outgoingDocs.documents.compactMap(Self.request)
        return (incoming, outgoing)
    }

    func sendFriendRequest(to profile: PublicProfile) async throws {
        let me = try uid
        if profile.id == me { throw BackendError.cannotAddYourself }

        let friendshipID = Self.friendshipID(me, profile.id)
        if try await db.collection("friendships").document(friendshipID).getDocument().exists {
            throw BackendError.alreadyFriends
        }
        let existing = try await db.collection("friendRequests")
            .whereField("fromID", isEqualTo: me)
            .whereField("toID", isEqualTo: profile.id)
            .whereField("status", isEqualTo: "pending")
            .getDocuments()
        if !existing.documents.isEmpty { throw BackendError.requestAlreadySent }

        try await db.collection("friendRequests").document().setData([
            "fromID": me,
            "fromName": myName,
            "toID": profile.id,
            "toName": profile.name,
            "status": "pending",
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    func respond(to request: FriendRequest, accept: Bool) async throws {
        let batch = db.batch()
        batch.updateData(["status": accept ? "accepted" : "declined"], forDocument: db.collection("friendRequests").document(request.id))
        if accept {
            batch.setData([
                "members": [request.fromID, request.toID],
                "names": [request.fromID: request.fromName, request.toID: request.toName],
                "since": FieldValue.serverTimestamp(),
                "requestID": request.id,
            ], forDocument: db.collection("friendships").document(Self.friendshipID(request.fromID, request.toID)))
        }
        try await batch.commit()
    }

    func removeFriend(_ friend: Friend) async throws {
        let me = try uid
        try await db.collection("friendships").document(Self.friendshipID(me, friend.id)).delete()
    }

    // MARK: Challenges

    func fetchChallenges() async throws -> [Challenge] {
        let me = try uid
        let docs = try await db.collection("challenges").whereField("memberIds", arrayContains: me).getDocuments().documents
        return docs.compactMap(Self.challenge).sorted { $0.startDate > $1.startDate }
    }

    func createChallenge(_ draft: ChallengeDraft, friends: [Friend]) async throws -> Challenge {
        let me = try uid
        let invited = friends.filter { draft.friendIDs.contains($0.id) }
        let members = [ChallengeMember(id: me, name: myName, state: .joined, checkIns: [])]
            + invited.map { ChallengeMember(id: $0.id, name: $0.name, state: .invited, checkIns: []) }

        let ref = db.collection("challenges").document()
        let challenge = Challenge(
            id: ref.documentID,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            category: draft.category,
            type: draft.type,
            creatorID: me,
            startDate: draft.startDate.startOfDay,
            durationDays: draft.durationDays,
            members: members,
            createdAt: .now
        )

        var memberMap: [String: Any] = [:]
        var progress: [String: Any] = [:]
        for member in members {
            memberMap[member.id] = ["name": member.name, "state": member.state.rawValue]
            progress[member.id] = [String]()
        }

        try await ref.setData([
            "title": challenge.title,
            "category": challenge.category.rawValue,
            "type": challenge.type.rawValue,
            "creatorID": me,
            "startDay": DayKey.string(from: challenge.startDate),
            "durationDays": challenge.durationDays,
            "memberIds": members.map(\.id),
            "members": memberMap,
            "progress": progress,
            "createdAt": FieldValue.serverTimestamp(),
        ])
        return challenge
    }

    func respondToInvite(_ challenge: Challenge, accept: Bool) async throws {
        let me = try uid
        try await db.collection("challenges").document(challenge.id).updateData([
            "members.\(me).state": accept ? ChallengeMember.State.joined.rawValue : ChallengeMember.State.declined.rawValue,
        ])
    }

    func setCheckIn(_ challenge: Challenge, day: Date, done: Bool) async throws {
        let me = try uid
        let key = DayKey.string(from: day)
        try await db.collection("challenges").document(challenge.id).updateData([
            "progress.\(me)": done ? FieldValue.arrayUnion([key]) : FieldValue.arrayRemove([key]),
        ])
    }

    func leaveChallenge(_ challenge: Challenge) async throws {
        let me = try uid
        let ref = db.collection("challenges").document(challenge.id)
        if challenge.creatorID == me {
            try await ref.delete()
        } else {
            try await ref.updateData([
                "memberIds": FieldValue.arrayRemove([me]),
                "members.\(me)": FieldValue.delete(),
                "progress.\(me)": FieldValue.delete(),
            ])
        }
    }

    // MARK: Goal backup

    private func goalsCollection(_ uid: String) -> CollectionReference {
        db.collection("users").document(uid).collection("goals")
    }

    func fetchGoalBackups() async throws -> [GoalBackup] {
        let me = try uid
        do {
            return try await goalsCollection(me).getDocuments().documents.compactMap { doc in
                let data = doc.data()
                guard let title = data["title"] as? String else { return nil }
                return GoalBackup(
                    id: doc.documentID,
                    title: title,
                    category: data["category"] as? String ?? GoalCategory.personal.rawValue,
                    targetDays: data["targetDays"] as? Int ?? 30,
                    startDay: data["startDay"] as? String ?? DayKey.string(from: .now),
                    reminderEnabled: data["reminderEnabled"] as? Bool ?? false,
                    reminderHour: data["reminderHour"] as? Int ?? 9,
                    reminderMinute: data["reminderMinute"] as? Int ?? 0,
                    isArchived: data["isArchived"] as? Bool ?? false,
                    createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? .now,
                    completedDays: data["completedDays"] as? [String] ?? []
                )
            }
        } catch {
            throw Self.map(error)
        }
    }

    func replaceGoalBackups(with backups: [GoalBackup]) async throws {
        let me = try uid
        let collection = goalsCollection(me)
        do {
            let remoteIDs = Set(try await collection.getDocuments().documents.map(\.documentID))
            let localIDs = Set(backups.map(\.id))

            // Firestore batches hold up to 500 writes.
            var operations: [(WriteBatch) -> Void] = []
            for backup in backups {
                operations.append { batch in
                    batch.setData([
                        "title": backup.title,
                        "category": backup.category,
                        "targetDays": backup.targetDays,
                        "startDay": backup.startDay,
                        "reminderEnabled": backup.reminderEnabled,
                        "reminderHour": backup.reminderHour,
                        "reminderMinute": backup.reminderMinute,
                        "isArchived": backup.isArchived,
                        "createdAt": Timestamp(date: backup.createdAt),
                        "completedDays": backup.completedDays,
                        "updatedAt": FieldValue.serverTimestamp(),
                    ], forDocument: collection.document(backup.id))
                }
            }
            for removed in remoteIDs.subtracting(localIDs) {
                operations.append { batch in batch.deleteDocument(collection.document(removed)) }
            }
            for start in stride(from: 0, to: operations.count, by: 450) {
                let batch = db.batch()
                operations[start..<min(start + 450, operations.count)].forEach { $0(batch) }
                try await batch.commit()
            }
        } catch {
            throw Self.map(error)
        }
    }

    // MARK: Invites

    func friendInviteCode() async throws -> String {
        let me = try uid
        let userRef = db.collection("users").document(me)
        if let existing = try await userRef.getDocument().data()?["inviteCode"] as? String, !existing.isEmpty {
            return existing
        }
        let code = InviteLinkBuilder.randomCode()
        let batch = db.batch()
        batch.setData([
            "kind": Invite.Kind.friend.rawValue,
            "ownerID": me,
            "ownerName": myName,
            "createdAt": FieldValue.serverTimestamp(),
        ], forDocument: db.collection("invites").document(code))
        batch.setData(["inviteCode": code], forDocument: userRef, merge: true)
        try await batch.commit()
        return code
    }

    func challengeInviteCode(for challenge: Challenge) async throws -> String {
        let me = try uid
        if let existing = challenge.inviteCode, !existing.isEmpty { return existing }
        let code = InviteLinkBuilder.randomCode()
        let batch = db.batch()
        batch.setData([
            "kind": Invite.Kind.challenge.rawValue,
            "ownerID": me,
            "ownerName": myName,
            "challengeID": challenge.id,
            "title": challenge.title,
            "category": challenge.category.rawValue,
            "durationDays": challenge.durationDays,
            "createdAt": FieldValue.serverTimestamp(),
        ], forDocument: db.collection("invites").document(code))
        batch.updateData(["inviteCode": code], forDocument: db.collection("challenges").document(challenge.id))
        try await batch.commit()
        return code
    }

    func fetchInvite(code: String) async throws -> Invite {
        let snapshot: DocumentSnapshot
        do {
            snapshot = try await db.collection("invites").document(code).getDocument()
        } catch {
            throw Self.map(error)
        }
        guard let data = snapshot.data(),
              let kind = Invite.Kind(rawValue: data["kind"] as? String ?? ""),
              let ownerID = data["ownerID"] as? String
        else { throw BackendError.inviteNotFound }
        return Invite(
            code: code,
            kind: kind,
            ownerID: ownerID,
            ownerName: data["ownerName"] as? String ?? "",
            challengeID: data["challengeID"] as? String,
            challengeTitle: data["title"] as? String,
            challengeCategory: GoalCategory(rawValue: data["category"] as? String ?? ""),
            challengeDays: data["durationDays"] as? Int
        )
    }

    func acceptInvite(_ invite: Invite) async throws {
        let me = try uid
        do {
            switch invite.kind {
            case .friend:
                if invite.ownerID == me { throw BackendError.cannotAddYourself }
                let ref = db.collection("friendships").document(Self.friendshipID(me, invite.ownerID))
                if try await ref.getDocument().exists { throw BackendError.alreadyFriends }
                try await ref.setData([
                    "members": [invite.ownerID, me],
                    "names": [invite.ownerID: invite.ownerName, me: myName],
                    "since": FieldValue.serverTimestamp(),
                    "inviteCode": invite.code,
                ])
            case .challenge:
                guard let challengeID = invite.challengeID else { throw BackendError.inviteNotFound }
                try await db.collection("challenges").document(challengeID).updateData([
                    "memberIds": FieldValue.arrayUnion([me]),
                    "members.\(me)": ["name": myName, "state": ChallengeMember.State.joined.rawValue],
                    "progress.\(me)": [String](),
                ])
            }
        } catch {
            throw Self.map(error)
        }
    }

    // MARK: Chat

    private func messagesCollection(_ challenge: Challenge) -> CollectionReference {
        db.collection("challenges").document(challenge.id).collection("messages")
    }

    func messages(in challenge: Challenge) -> AsyncThrowingStream<[ChatMessage], Error> {
        let query = messagesCollection(challenge).order(by: "createdAt").limit(toLast: 150)
        return AsyncThrowingStream { continuation in
            let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: Self.map(error))
                    return
                }
                let messages = snapshot?.documents.compactMap(Self.message) ?? []
                continuation.yield(messages)
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    func sendMessage(in challenge: Challenge, text: String, cheer: Cheer?) async throws {
        let me = try uid
        do {
            try await messagesCollection(challenge).document().setData([
                "senderID": me,
                "senderName": myName,
                "text": String(text.prefix(ChatMessage.textLimit)),
                "cheer": cheer?.rawValue ?? "",
                "createdAt": FieldValue.serverTimestamp(),
            ])
        } catch {
            throw Self.map(error)
        }
    }

    func deleteMessage(_ message: ChatMessage, in challenge: Challenge) async throws {
        try await messagesCollection(challenge).document(message.id).delete()
    }

    // MARK: Parsing

    nonisolated private static func message(_ doc: QueryDocumentSnapshot) -> ChatMessage? {
        // `.estimate` gives just-sent messages a local time until the server confirms it.
        let data = doc.data(with: .estimate)
        guard let senderID = data["senderID"] as? String else { return nil }
        return ChatMessage(
            id: doc.documentID,
            senderID: senderID,
            senderName: data["senderName"] as? String ?? "",
            text: data["text"] as? String ?? "",
            cheer: Cheer(rawValue: data["cheer"] as? String ?? ""),
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? .now
        )
    }

    private static func friendshipID(_ a: String, _ b: String) -> String {
        [a, b].sorted().joined(separator: "_")
    }

    private static func publicProfile(_ doc: QueryDocumentSnapshot) -> PublicProfile {
        let data = doc.data()
        return PublicProfile(
            id: doc.documentID,
            name: data["name"] as? String ?? "",
            bio: data["bio"] as? String ?? "",
            favoriteHabit: data["favoriteHabit"] as? String ?? "",
            favoriteCategory: GoalCategory(rawValue: data["favoriteCategory"] as? String ?? ""),
            showcase: data["showcase"] as? [String] ?? [],
            photo: data["photo"] as? Data
        )
    }

    private static func request(_ doc: QueryDocumentSnapshot) -> FriendRequest? {
        let data = doc.data()
        guard let fromID = data["fromID"] as? String, let toID = data["toID"] as? String else { return nil }
        return FriendRequest(
            id: doc.documentID,
            fromID: fromID,
            fromName: data["fromName"] as? String ?? "",
            toID: toID,
            toName: data["toName"] as? String ?? "",
            status: FriendRequest.Status(rawValue: data["status"] as? String ?? "") ?? .pending,
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? .now
        )
    }

    private static func challenge(_ doc: QueryDocumentSnapshot) -> Challenge? {
        let data = doc.data()
        guard let title = data["title"] as? String,
              let startDay = data["startDay"] as? String,
              let startDate = DayKey.date(from: startDay),
              let duration = data["durationDays"] as? Int
        else { return nil }

        let memberMap = data["members"] as? [String: [String: Any]] ?? [:]
        let progress = data["progress"] as? [String: [String]] ?? [:]
        let members = memberMap.map { id, info in
            ChallengeMember(
                id: id,
                name: info["name"] as? String ?? "",
                state: ChallengeMember.State(rawValue: info["state"] as? String ?? "") ?? .invited,
                checkIns: Set(progress[id] ?? [])
            )
        }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }

        return Challenge(
            id: doc.documentID,
            title: title,
            category: GoalCategory(rawValue: data["category"] as? String ?? "") ?? .personal,
            type: ChallengeType(rawValue: data["type"] as? String ?? "") ?? .group,
            creatorID: data["creatorID"] as? String ?? "",
            startDate: startDate.startOfDay,
            durationDays: duration,
            members: members,
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? .now,
            inviteCode: data["inviteCode"] as? String
        )
    }

    /// Turns Firebase errors into friendly messages.
    nonisolated private static func map(_ error: Error) -> Error {
        if error is BackendError { return error }
        let nsError = error as NSError
        guard nsError.domain == "FIRAuthErrorDomain" else {
            // 14 = UNAVAILABLE (offline / server unreachable)
            if nsError.domain == "FIRFirestoreErrorDomain", nsError.code == 14 {
                return BackendError.network
            }
            return BackendError.unknown(nsError.localizedDescription)
        }
        switch nsError.code {
        case 17007: return BackendError.emailInUse
        case 17008: return BackendError.invalidEmail
        case 17026: return BackendError.weakPassword
        case 17009, 17011, 17004: return BackendError.wrongCredentials
        case 17020: return BackendError.network
        case 17010: return BackendError.tooManyAttempts
        case 17014: return BackendError.requiresRecentLogin
        default: return BackendError.unknown(nsError.localizedDescription)
        }
    }
}

#else

enum FirebaseSetup {
    static var hasConfigFile: Bool { false }
    static func configureIfPossible() {}
    static var isReady: Bool { false }
}

#endif
