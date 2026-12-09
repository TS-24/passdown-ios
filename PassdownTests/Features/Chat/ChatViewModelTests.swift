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

    private func summary(chatID: UUID? = nil) -> ChatSummary {
        let chatID = chatID ?? self.chatID
        let listing = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
        let offer = OfferSummary(
            offer: Offer(id: UUID(), listingID: listing.id, bidderID: PreviewData.ava.id, kind: .offer, cashDollars: 10, itemIDs: [], note: "", status: .accepted, createdAt: start),
            listing: listing, bidder: UserSummary(PreviewData.ava), items: []
        )
        return ChatSummary(chat: Chat(id: chatID, offerID: offer.id, listingID: listing.id, participantIDs: [PreviewData.jordan.id, PreviewData.ava.id]), offer: offer, otherPerson: UserSummary(PreviewData.ava))
    }

    /// The chat reminds both people where and when the seller said to pick up, from the listing itself.
    @Test func remindsOfTheListingsPickupSpotAndTime() {
        let summary = summary()
        let viewModel = ChatViewModel(summary: summary, viewerID: PreviewData.jordan.id, pickupSpotName: "Breen Student Union", chatService: SpyChatService(streamed: []))

        #expect(viewModel.pickupSpotName == "Breen Student Union")
        #expect(viewModel.pickupDeadline == summary.offer.listing.listing.availableUntil)
        let campusTimeZone = TimeZone(identifier: "America/New_York")!
        #expect(viewModel.pickupTimeText(in: campusTimeZone) == DeadlineFormatter(timeZone: campusTimeZone).pickupBy(viewModel.pickupDeadline, now: .now))
    }

    /// Hiding the reminder is remembered for that chat, so it stays hidden when the chat opens again.
    @Test func hiddenPickupReminderStaysHiddenForThatChatOnly() throws {
        let settings = try #require(UserDefaults(suiteName: "ChatViewModelTests-\(UUID())"))
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: SpyChatService(streamed: []), settings: settings)
        #expect(!viewModel.isPickupReminderHidden)

        viewModel.hidePickupReminder()

        #expect(viewModel.isPickupReminderHidden)
        let reopened = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: SpyChatService(streamed: []), settings: settings)
        #expect(reopened.isPickupReminderHidden)
        let otherChat = ChatViewModel(summary: summary(chatID: UUID()), viewerID: PreviewData.jordan.id, chatService: SpyChatService(streamed: []), settings: settings)
        #expect(!otherChat.isPickupReminderHidden)
    }

    /// The header keeps the pickup spot in view after the reminder is hidden.
    @Test func headerNamesThePickupSpot() {
        let summary = summary()
        let withSpot = ChatViewModel(summary: summary, viewerID: PreviewData.jordan.id, pickupSpotName: "West Dorms", chatService: SpyChatService(streamed: []))
        let withoutSpot = ChatViewModel(summary: summary, viewerID: PreviewData.jordan.id, chatService: SpyChatService(streamed: []))

        #expect(withSpot.contextText == "\(summary.offer.chatContextText) · West Dorms")
        #expect(withoutSpot.contextText == summary.offer.chatContextText)
    }

    /// Opening a chat names the listing's pickup spot from the campus, the way Listing Detail does.
    @Test func loaderNamesTheListingsPickupSpot() async throws {
        let backend = DummyBackend()
        let loader = ChatLoaderViewModel(route: .chat(DummySeed.Chats.deskChatID), chatService: backend, campusService: backend)

        await loader.load()

        guard case .loaded(let summary, _, let pickupSpotName) = loader.state else {
            Issue.record("The chat didn't load")
            return
        }
        let campus = try await backend.currentCampus()
        #expect(pickupSpotName != nil)
        #expect(pickupSpotName == campus.area(withID: summary.offer.listing.listing.pickupAreaID)?.name)
    }

    @Test func appendsStreamedMessagesInOrder() async {
        let first = message("Hi", secondsIn: 1)
        let service = SpyChatService(streamed: [message("Second", secondsIn: 2), first, message("Third", secondsIn: 3), first])
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: service)

        await viewModel.listen()

        #expect(viewModel.messages.map(\.body) == ["Hi", "Second", "Third"])
    }

    @Test func sendFailureKeepsTextAndShowsRetry() async {
        let service = SpyChatService(sendError: URLError(.notConnectedToInternet))
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: service)
        viewModel.draft = "Student Union at 3?"

        await viewModel.send()

        #expect(viewModel.draft == "Student Union at 3?")
        #expect(viewModel.didFailToSend)
        #expect(viewModel.messages.isEmpty)
    }

    @Test func sentMessageAppearsOnceAndClearsDraft() async {
        let service = SpyChatService()
        let viewModel = ChatViewModel(summary: summary(), viewerID: PreviewData.jordan.id, chatService: service)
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
