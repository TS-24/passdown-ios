import Foundation
import Testing
@testable import Passdown

@MainActor
struct ChatViewModelTests {
    private let chatID = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func message(_ body: String, secondsIn: TimeInterval, id: UUID = UUID()) -> Message {
        Message(id: id, chatID: chatID, senderID: PreviewData.ava.id, body: body, createdAt: start.addingTimeInterval(secondsIn))
    }

    private func summary() -> ChatSummary {
        let listing = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
        let offer = OfferSummary(
            offer: Offer(id: UUID(), listingID: listing.id, bidderID: PreviewData.ava.id, kind: .offer, cashDollars: 10, itemIDs: [], note: "", status: .accepted, createdAt: start),
            listing: listing, bidder: UserSummary(PreviewData.ava), items: []
        )
        return ChatSummary(chat: Chat(id: chatID, offerID: offer.id, listingID: listing.id, participantIDs: [PreviewData.jordan.id, PreviewData.ava.id]), offer: offer, otherPerson: UserSummary(PreviewData.ava))
    }

    @Test func appendsStreamedMessagesInOrder() async {
        let first = message("Hi", secondsIn: 1)
        let service = SpyChatService(streamed: [message("Second", secondsIn: 2), first, message("Third", secondsIn: 3), first])
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: service, safetyService: DummyBackend())

        await viewModel.listen()

        #expect(viewModel.messages.map(\.body) == ["Hi", "Second", "Third"])
    }

    @Test func sendFailureKeepsTextAndShowsRetry() async {
        let service = SpyChatService(sendError: URLError(.notConnectedToInternet))
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: service, safetyService: DummyBackend())
        viewModel.draft = "Student Union at 3?"

        await viewModel.send()

        #expect(viewModel.draft == "Student Union at 3?")
        #expect(viewModel.didFailToSend)
        #expect(viewModel.messages.isEmpty)
    }

    @Test func sentMessageAppearsOnceAndClearsDraft() async {
        let service = SpyChatService()
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: service, safetyService: DummyBackend())
        viewModel.draft = "  On my way  "

        await viewModel.send()

        #expect(viewModel.draft.isEmpty)
        #expect(viewModel.messages.map(\.body) == ["On my way"])
        #expect(!viewModel.didFailToSend)
    }
}

private actor SpyChatService: ChatServiceProtocol {
    private let streamed: [Message]
    private let sendError: Error?

    init(streamed: [Message] = [], sendError: Error? = nil) {
        self.streamed = streamed
        self.sendError = sendError
    }

    func chats() async throws -> [ChatSummary] { [] }
    func chat(id: UUID) async throws -> ChatSummary { throw URLError(.fileDoesNotExist) }
    func chat(forOffer offerID: UUID) async throws -> ChatSummary { throw URLError(.fileDoesNotExist) }

    nonisolated func messages(chatID: UUID) -> AsyncThrowingStream<Message, Error> {
        AsyncThrowingStream { continuation in
            Task {
                for message in await self.streamed { continuation.yield(message) }
                continuation.finish()
            }
        }
    }

    func send(_ body: String, chatID: UUID) async throws -> Message {
        if let sendError { throw sendError }
        return Message(id: UUID(), chatID: chatID, senderID: PreviewData.jordan.id, body: body, createdAt: .now)
    }
}
