import Foundation

/// Canned chats for previews and unit tests that don't need the whole dummy backend.
actor MockChatService: ChatServiceProtocol {
    private let chatList: [ChatSummary]

    init(chats: [ChatSummary] = []) {
        chatList = chats
    }

    func chats() async throws -> [ChatSummary] { chatList }

    func chat(id: UUID) async throws -> ChatSummary {
        guard let chat = chatList.first(where: { $0.id == id }) else { throw DummyBackendError.notFound }
        return chat
    }

    func chat(forOffer offerID: UUID) async throws -> ChatSummary {
        guard let chat = chatList.first(where: { $0.offer.id == offerID }) else { throw DummyBackendError.notFound }
        return chat
    }

    nonisolated func messages(chatID: UUID) -> AsyncThrowingStream<Message, Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func send(_ body: String, chatID: UUID) async throws -> Message {
        Message(id: UUID(), chatID: chatID, senderID: UUID(), body: body, createdAt: .now)
    }
}
