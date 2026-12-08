import Foundation

/// Chats are visible only to their two participants (the plan's RLS rule).
extension DummyBackend: ChatServiceProtocol {
    private static let cannedReplyDelay: Duration = .seconds(2)

    func chats() async throws -> [ChatSummary] {
        let viewer = try requireCurrentUser()
        return try chats
            .filter { chat in chat.participantIDs.contains(viewer.id) && !chat.participantIDs.contains(where: isBlocked) }
            .map { try chatSummary($0, viewerID: viewer.id) }
            .sorted { ($0.lastMessage?.createdAt ?? .distantPast) > ($1.lastMessage?.createdAt ?? .distantPast) }
    }

    func chat(id: UUID) async throws -> ChatSummary {
        let viewer = try requireCurrentUser()
        return try chatSummary(participantChat { $0.id == id && $0.participantIDs.contains(viewer.id) }, viewerID: viewer.id)
    }

    func chat(forOffer offerID: UUID) async throws -> ChatSummary {
        let viewer = try requireCurrentUser()
        return try chatSummary(participantChat { $0.offerID == offerID && $0.participantIDs.contains(viewer.id) }, viewerID: viewer.id)
    }

    nonisolated func messages(chatID: UUID) -> AsyncThrowingStream<Message, Error> {
        AsyncThrowingStream { continuation in
            let listenerID = UUID()
            Task { await self.addListener(listenerID, chatID: chatID, continuation: continuation) }
            continuation.onTermination = { _ in
                Task { await self.removeListener(listenerID, chatID: chatID) }
            }
        }
    }

    func send(_ body: String, chatID: UUID) async throws -> Message {
        let sender = try requireCurrentUser()
        if sender.role == .community && sender.verification != .community { throw CommunityError.notVerified }
        let chat = try participantChat { $0.id == chatID && $0.participantIDs.contains(sender.id) }
        guard !chat.participantIDs.contains(where: isBlocked) else { throw SafetyError.blocked }
        guard !chat.isReadOnly(now: .now) else { throw ChatError.readOnly }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ChatError.emptyMessage }
        guard trimmed.count <= Message.maxLength else { throw ChatError.tooLong }

        let message = Message(id: UUID(), chatID: chatID, senderID: sender.id, body: trimmed, createdAt: .now)
        deliver(message)
        scheduleCannedReply(in: chat, to: sender.id)
        return message
    }

    /// Opened inside `acceptOffer`, as the plan's amended RPC does.
    func openChat(for offer: Offer, sellerID: UUID) {
        guard !chats.contains(where: { $0.offerID == offer.id }) else { return }
        chats.append(Chat(id: UUID(), offerID: offer.id, listingID: offer.listingID, participantIDs: [sellerID, offer.bidderID]))
    }

    private func addListener(_ listenerID: UUID, chatID: UUID, continuation: AsyncThrowingStream<Message, Error>.Continuation) {
        guard let viewer = currentUserID, chats.contains(where: { $0.id == chatID && $0.participantIDs.contains(viewer) }) else {
            continuation.finish(throwing: DummyBackendError.notFound)
            return
        }
        for message in messages.filter({ $0.chatID == chatID }).sorted(by: { $0.createdAt < $1.createdAt }) {
            continuation.yield(message)
        }
        messageListeners[chatID, default: [:]][listenerID] = continuation
    }

    private func removeListener(_ listenerID: UUID, chatID: UUID) {
        messageListeners[chatID]?[listenerID] = nil
    }

    private func deliver(_ message: Message) {
        messages.append(message)
        for continuation in messageListeners[message.chatID, default: [:]].values {
            continuation.yield(message)
        }
    }

    /// The other person answers once per chat per launch, so live delivery is visible without a second device.
    private func scheduleCannedReply(in chat: Chat, to senderID: UUID) {
        guard !repliedChatIDs.contains(chat.id), let otherID = chat.participantIDs.first(where: { $0 != senderID }) else { return }
        repliedChatIDs.insert(chat.id)
        Task {
            do {
                try await Task.sleep(for: Self.cannedReplyDelay)
            } catch {
                return
            }
            self.deliver(Message(id: UUID(), chatID: chat.id, senderID: otherID, body: String(localized: "Sounds good, see you then!"), createdAt: .now))
        }
    }

    private func participantChat(_ matches: (Chat) -> Bool) throws -> Chat {
        guard let chat = chats.first(where: matches) else { throw DummyBackendError.notFound }
        return chat
    }

    private func chatSummary(_ chat: Chat, viewerID: UUID) throws -> ChatSummary {
        guard let offer = offers.first(where: { $0.id == chat.offerID }),
              let otherID = chat.participantIDs.first(where: { $0 != viewerID }),
              let otherPerson = summary(of: otherID) else {
            throw DummyBackendError.notFound
        }
        let lastMessage = messages.filter { $0.chatID == chat.id }.max { $0.createdAt < $1.createdAt }
        return ChatSummary(chat: chat, offer: try offerSummary(offer), otherPerson: otherPerson, lastMessage: lastMessage)
    }
}
