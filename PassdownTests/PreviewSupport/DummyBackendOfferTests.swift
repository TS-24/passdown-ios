import Foundation
import Testing
@testable import Passdown

/// The dummy backend's copy of the offer RPCs, which every offer screen relies on.
struct DummyBackendOfferTests {
    private typealias Seed = DummySeed.Offers

    private func status(_ listingID: UUID, in backend: DummyBackend) async throws -> ListingStatus {
        try await backend.listing(id: listingID).listing.status
    }

    private func offerStatus(_ offerID: UUID, in backend: DummyBackend) async throws -> OfferStatus? {
        await backend.offers.first { $0.id == offerID }?.status
    }

    private func signIn(_ backend: DummyBackend, as name: String) async throws {
        _ = try await backend.verifyEmailCode(email: "\(name)@\(DummySeed.campusDomain)", code: "123456")
    }

    @Test func acceptReservesListingAndItems() async throws {
        let backend = DummyBackend()

        let accepted = try await backend.acceptOffer(id: Seed.samOttomanOnFridge)

        #expect(accepted.offer.status == .accepted)
        #expect(try await status(PreviewData.fridge.id, in: backend) == .reserved)
        #expect(try await status(DummySeed.Listings.ottomanID, in: backend) == .reserved)
    }

    @Test func acceptClosesOtherOffers() async throws {
        let backend = DummyBackend()

        _ = try await backend.acceptOffer(id: Seed.samOttomanOnFridge)

        for other in [Seed.priyaCashOnFridge, Seed.marcusLampOnFridge, Seed.avaCashOnFridge] {
            #expect(try await offerStatus(other, in: backend) == .closed)
        }
    }

    @Test func acceptMarksOffersSharingItemUnavailable() async throws {
        let backend = DummyBackend()

        _ = try await backend.acceptOffer(id: Seed.samOttomanOnFridge)

        #expect(try await offerStatus(Seed.samOttomanOnBookshelf, in: backend) == .unavailable)
    }

    @Test func acceptRejectsUnavailableItem() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "marcus")
        try await backend.withdrawListing(id: DummySeed.Listings.lampID)
        try await signIn(backend, as: "jordan")

        await #expect(throws: OfferError.itemUnavailable) {
            try await backend.acceptOffer(id: Seed.marcusLampOnFridge)
        }
        #expect(try await status(PreviewData.fridge.id, in: backend) == .active)
    }

    @Test func acceptAfterAnotherWonShowsAlreadyAccepted() async throws {
        let backend = DummyBackend()
        _ = try await backend.acceptOffer(id: Seed.samOttomanOnFridge)

        await #expect(throws: OfferError.alreadyAccepted) {
            try await backend.acceptOffer(id: Seed.priyaCashOnFridge)
        }
    }

    @Test func claimNeedsSellerAcceptThenShowsAccepted() async throws {
        let backend = DummyBackend()
        let claim = try await backend.submitOffer(OfferDraft(listingID: DummySeed.Listings.caddyID, kind: .claim))
        #expect(try await backend.sentOffers().first { $0.id == claim.id }?.offer.status == .pending)

        try await signIn(backend, as: "chris")
        _ = try await backend.acceptOffer(id: claim.id)
        try await signIn(backend, as: "jordan")

        #expect(try await backend.sentOffers().first { $0.id == claim.id }?.offer.status == .accepted)
    }

    @Test func secondPendingOfferIsRejected() async throws {
        let backend = DummyBackend()
        _ = try await backend.submitOffer(OfferDraft(listingID: DummySeed.Listings.caddyID, kind: .claim))

        await #expect(throws: OfferError.alreadyPending) {
            try await backend.submitOffer(OfferDraft(listingID: DummySeed.Listings.caddyID, kind: .claim))
        }
    }

    @Test func submitChecksOfferRules() async throws {
        let backend = DummyBackend()

        await #expect(throws: OfferError.invalid([.cashOnlyRequiresBid])) {
            try await backend.submitOffer(OfferDraft(listingID: DummySeed.Listings.chairID, kind: .offer, cashDollars: 10))
        }
    }

    @Test func nonOwnersSeeNoOtherBiddersOffers() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "ella")

        #expect(try await backend.offers(forListing: PreviewData.fridge.id).isEmpty)
    }

    @Test func receivedCountsPendingOffers() async throws {
        let received = try await DummyBackend().receivedOffersByListing()

        #expect(received.first { $0.id == PreviewData.fridge.id }?.pendingCount == 4)
    }

    @Test func declineAndWithdrawFinishTheOffer() async throws {
        let backend = DummyBackend()
        try await backend.declineOffer(id: Seed.priyaCashOnFridge)
        try await backend.withdrawOffer(id: Seed.jordanMonitorOnBookshelf)

        #expect(try await offerStatus(Seed.priyaCashOnFridge, in: backend) == .declined)
        #expect(try await offerStatus(Seed.jordanMonitorOnBookshelf, in: backend) == .withdrawn)
    }

    @Test func feedShowsResponseCount() async throws {
        #expect(try await DummyBackend().listing(id: PreviewData.fridge.id).responseCount == 4)
    }
}
