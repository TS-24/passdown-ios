import Foundation
import Testing
@testable import Passdown

/// The dummy backend's chat and Passed Down behavior: participants only, and a trade closes as a whole.
struct DummyBackendChatTests {
    private typealias Offers = DummySeed.Offers

    private func signIn(_ backend: DummyBackend, as name: String) async throws {
        _ = try await backend.verifyEmailCode(email: "\(name)@\(DummySeed.campusDomain)", code: "123456")
    }

    @Test func chatCreatedOnAccept() async throws {
        let backend = DummyBackend()
        _ = try await backend.acceptOffer(id: Offers.samOttomanOnFridge)

        let chat = try await backend.chat(forOffer: Offers.samOttomanOnFridge)

        #expect(Set(chat.chat.participantIDs) == [PreviewData.jordan.id, DummySeed.Cast.sam.id])
        #expect(chat.otherPerson.displayName == "Sam R.")
    }

    @Test func chatParticipantsOnly() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "ella")

        #expect(try await backend.chats().isEmpty)
        await #expect(throws: DummyBackendError.notFound) {
            try await backend.send("Hi", chatID: DummySeed.Chats.fanChatID)
        }
    }

    @Test func sentMessageReachesOpenStreamAfterHistory() async throws {
        let backend = DummyBackend()
        var received: [String] = []

        let stream = backend.messages(chatID: DummySeed.Chats.fanChatID)
        var iterator = stream.makeAsyncIterator()
        for _ in 0..<3 { received.append(try await iterator.next()?.body ?? "") }
        _ = try await backend.send("See you there", chatID: DummySeed.Chats.fanChatID)
        received.append(try await iterator.next()?.body ?? "")

        #expect(received.first == "Fan's yours! When can you grab it?")
        #expect(received.last == "See you there")
    }

    @Test func readOnlyChatRejectsMessages() async throws {
        let backend = DummyBackend()

        await #expect(throws: ChatError.readOnly) {
            try await backend.send("Hello again", chatID: DummySeed.Chats.textbookChatID)
        }
    }

    @Test func markPassedDownClosesTradeItems() async throws {
        let backend = DummyBackend()
        _ = try await backend.acceptOffer(id: Offers.samOttomanOnFridge)

        let result = try await backend.markPassedDown(listingID: PreviewData.fridge.id)

        #expect(try await backend.listing(id: PreviewData.fridge.id).listing.status == .passedDown)
        #expect(try await backend.listing(id: DummySeed.Listings.ottomanID).listing.status == .passedDown)
        #expect(result.closedTitles == ["Mini fridge, 3.1 cu ft", "Storage ottoman"])
        #expect(try await backend.chat(forOffer: Offers.samOttomanOnFridge).chat.readOnlyAfter != nil)
    }

    @Test func markPassedDownRequiresReserved() async throws {
        let backend = DummyBackend()

        await #expect(throws: OfferError.notReserved) {
            try await backend.markPassedDown(listingID: PreviewData.monitor.id)
        }
    }

    @Test func profileStatsCountBothParties() async throws {
        let backend = DummyBackend()
        let samBefore = try await backend.publicProfile(userID: DummySeed.Cast.sam.id).exchangeCount
        let jordanBefore = try await backend.publicProfile(userID: PreviewData.jordan.id).exchangeCount

        _ = try await backend.acceptOffer(id: Offers.samOttomanOnFridge)
        let result = try await backend.markPassedDown(listingID: PreviewData.fridge.id)

        #expect(try await backend.publicProfile(userID: DummySeed.Cast.sam.id).exchangeCount == samBefore + 1)
        #expect(try await backend.publicProfile(userID: PreviewData.jordan.id).exchangeCount == jordanBefore + 1)
        #expect(result.exchangeCount == jordanBefore + 1)
    }
}
