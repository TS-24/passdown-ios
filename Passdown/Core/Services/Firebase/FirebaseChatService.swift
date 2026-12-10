import FirebaseAuth
import FirebaseFirestore
import Foundation

/// One chat per accepted offer, sharing its ID; messages arrive live through a snapshot listener.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseChatService: ChatServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let profiles: FirebaseProfileService
    let offers: FirebaseOfferService
    let blocks: FirebaseBlockList

    /// Leaves out chats with anyone blocked either way, whose offers the rules no longer let me read,
    /// and with anyone who deleted their account.
    func chats() async throws -> [ChatSummary] {
        let blocked = try await blocks.blockedUIDs()
        let snapshot = try await firestore.collection("chats")
            .whereField("participant_ids", arrayContains: signedInUID())
            .order(by: "updated_at", descending: true)
            .getDocuments()
        var chats: [ChatSummary] = []
        for document in snapshot.documents {
            guard blocked.isDisjoint(with: document.get("participant_ids") as? [String] ?? []) else { continue }
            let chat = try await summary(of: document)
            guard !chat.otherPerson.isDeleted else { continue }
            chats.append(chat)
        }
        return chats
    }

    func chat(id: UUID) async throws -> ChatSummary {
        try await summary(of: chatDocument(id).getDocument())
    }

    func chat(forOffer offerID: UUID) async throws -> ChatSummary {
        try await chat(id: offerID)
    }

    func messages(chatID: UUID) -> AsyncThrowingStream<Message, Error> {
        AsyncThrowingStream { continuation in
            // Removed from onTermination, which is @Sendable; Firestore's registration is thread-safe but not marked so.
            nonisolated(unsafe) let listener = chatDocument(chatID).collection("messages")
                .order(by: "created_at")
                .addSnapshotListener { snapshot, error in
                    guard let snapshot else {
                        continuation.finish(throwing: error ?? FirebaseServiceError.malformedDocument)
                        return
                    }
                    do {
                        for change in snapshot.documentChanges where change.type == .added {
                            continuation.yield(try Self.message(from: change.document))
                        }
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    /// The message and the chat list's preview, in one batch as the rules expect.
    func send(_ body: String, chatID: UUID) async throws -> Message {
        let uid = try signedInUID()
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ChatError.emptyMessage }
        guard trimmed.count <= Message.maxLength else { throw ChatError.tooLong }
        let messageID = UUID()
        let chat = chatDocument(chatID)
        let message = chat.collection("messages").document(messageID.uuidString)
        let batch = firestore.batch()
        batch.setData([
            "id": messageID.uuidString,
            "chat_id": chatID.uuidString,
            "sender_id": uid,
            "body": trimmed,
            "created_at": FieldValue.serverTimestamp(),
        ], forDocument: message)
        batch.updateData([
            "last_message": ["sender_id": uid, "body": trimmed, "created_at": FieldValue.serverTimestamp()],
            "updated_at": FieldValue.serverTimestamp(),
        ], forDocument: chat)
        try await batch.commit()
        return try Self.message(from: await message.getDocument())
    }

    private func summary(of snapshot: DocumentSnapshot) async throws -> ChatSummary {
        let uid = try signedInUID()
        guard let participantUIDs = snapshot.get("participant_ids") as? [String],
              let otherUID = participantUIDs.first(where: { $0 != uid }) else {
            throw FirebaseServiceError.malformedDocument
        }
        let chat = try snapshot.decoded(as: Chat.self, replacing: [
            "id": snapshot.documentID,
            "participant_ids": participantUIDs.map { UUID(firebaseUID: $0).uuidString },
        ])
        guard let offer = try await offers.summary(ofOffer: chat.offerID),
              let otherPerson = try await profiles.profile(uid: otherUID) else {
            throw FirebaseServiceError.missingProfile
        }
        return ChatSummary(chat: chat, offer: offer, otherPerson: UserSummary(otherPerson))
    }

    /// A message just sent has no server time yet, so its estimate stands in until the server's arrives.
    private static func message(from snapshot: DocumentSnapshot) throws -> Message {
        guard var fields = snapshot.data(with: .estimate), let senderUID = fields["sender_id"] as? String else {
            throw FirebaseServiceError.malformedDocument
        }
        fields["id"] = snapshot.documentID
        fields["sender_id"] = UUID(firebaseUID: senderUID).uuidString
        return try Firestore.Decoder().decode(Message.self, from: fields)
    }

    private func signedInUID() throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        return uid
    }

    private func chatDocument(_ id: UUID) -> DocumentReference {
        firestore.document("chats/\(id.uuidString)")
    }
}
