import Foundation
import Testing
@testable import Passdown

/// Activity reads at a glance: plain-language sections, an item name, what happened, and one next step.
@MainActor
struct ActivityViewModelTests {
    @Test func sectionsComeInPlainLanguageOrder() async {
        let viewModel = await loadedActivity()
        #expect(viewModel.sections.map(\.kind) == [.needsResponse, .waitingForReply, .readyForPickup, .done])
    }

    @Test func incomingOffersSayWhoOfferedWhatForWhichItem() async throws {
        let needs = try #require(await loadedActivity().sections.first { $0.kind == .needsResponse })
        #expect(needs.items.map(\.detail) == [
            "Ava offered $28 for your mini fridge, 3.1 cu ft",
            "Sam offered their storage ottoman for your mini fridge, 3.1 cu ft",
            "Marcus offered their adjustable desk lamp + $10 for your mini fridge, 3.1 cu ft",
            "Priya offered $25 for your mini fridge, 3.1 cu ft",
            "Linda offered $40 for your 24\" monitor with HDMI cable",
        ])
        #expect(needs.items.first?.title == "Mini fridge, 3.1 cu ft")
        #expect(needs.items.allSatisfy { $0.actionTitle == "Review offer" && $0.status == .needsResponse })
        #expect(needs.items.allSatisfy { if case .receivedOffer = $0.destination { true } else { false } })
    }

    @Test func claimsAndBuyRequestsAskInsteadOfOffer() {
        let chris = UserSummary(DummySeed.Cast.chris)
        let fridge = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
        let buy = OfferSummary(offer: offer(.buy, cash: 25, on: fridge), listing: fridge, bidder: chris, items: [])
        let claim = OfferSummary(offer: offer(.claim, on: fridge, createdAt: .now - 60), listing: fridge, bidder: chris, items: [])

        let items = ActivityViewModel.items(received: [buy, claim], sent: [], chats: [])

        #expect(items.map(\.detail) == ["Chris asked to buy your mini fridge, 3.1 cu ft for $25", "Chris asked to claim your mini fridge, 3.1 cu ft"])
        #expect(items.map(\.actionTitle) == ["Review request", "Review request"])
    }

    @Test func sentOfferWaitsForTheSeller() async throws {
        let waiting = try #require(await loadedActivity().sections.first { $0.kind == .waitingForReply })
        let item = try #require(waiting.items.first)
        #expect(waiting.items.count == 1)
        #expect(item.title == "Bookshelf, 4 shelves")
        #expect(item.detail == "You offered your 24\" monitor with HDMI cable + $5 for Ella's bookshelf, 4 shelves")
        #expect(item.actionTitle == "View offer")
        #expect(item.status == .waiting)
        #expect(item.destination == .sentOffer(DummySeed.Offers.jordanMonitorOnBookshelf))
    }

    @Test func acceptedExchangesAreReadyForPickupOnBothSides() async throws {
        let ready = try #require(await loadedActivity().sections.first { $0.kind == .readyForPickup })
        #expect(ready.items.map(\.detail) == [
            "Marcus accepted your claim. Meet at a public campus spot to pick it up.",
            "You accepted Chris's buy request. Meet at a public campus spot to hand it over.",
        ])
        #expect(ready.items.map(\.destination) == [.chat(DummySeed.Chats.fanChatID), .chat(DummySeed.Chats.deskChatID)])
        #expect(ready.items.allSatisfy { $0.actionTitle == "Plan pickup" && $0.status == .accepted })
    }

    @Test func finishedExchangesSayHowTheyEnded() async throws {
        let done = try #require(await loadedActivity().sections.first { $0.kind == .done })
        #expect(done.items.map(\.detail) == ["Priya chose another offer", "You passed this down to Noah"])
        #expect(done.items.map(\.status) == [.notChosen, .passedDown])
        #expect(done.items.map(\.actionTitle) == ["View offer", "Open chat"])
    }

    @Test func emptyActivityHasNoSections() async {
        let viewModel = ActivityViewModel(offerService: MockOfferService(), chatService: MockChatService())
        await viewModel.load()
        #expect(viewModel.sections.isEmpty)
    }

    private func loadedActivity() async -> ActivityViewModel {
        let backend = DummyBackend()
        let viewModel = ActivityViewModel(offerService: backend, chatService: backend)
        await viewModel.load()
        return viewModel
    }

    private func offer(_ kind: OfferKind, cash: Int = 0, on listing: FeedListing, createdAt: Date = .now) -> Offer {
        Offer(
            id: UUID(), listingID: listing.id, bidderID: DummySeed.Cast.chris.id, kind: kind, cashDollars: cash,
            itemIDs: [], note: "", status: .pending, createdAt: createdAt
        )
    }
}
