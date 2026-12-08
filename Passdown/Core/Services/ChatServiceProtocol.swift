import Foundation

protocol ChatServiceProtocol: Sendable {
    func chats() async throws -> [ChatSummary]
    func chat(id: UUID) async throws -> ChatSummary
    /// The chat that opened when this offer was accepted.
    func chat(forOffer offerID: UUID) async throws -> ChatSummary
    /// Every message so far, then new ones as they arrive.
    func messages(chatID: UUID) -> AsyncThrowingStream<Message, Error>
    func send(_ body: String, chatID: UUID) async throws -> Message
}
