import Foundation
import Testing
@testable import Passdown

/// Profile puts the offers waiting on me up top, so they're found without digging through Activity.
@MainActor
struct ProfileNeedsResponseTests {
    @Test func listsWaitingOffersNewestFirst() async {
        let viewModel = await loadedProfile()

        #expect(viewModel.needsResponse.count == 5)
        #expect(viewModel.needsResponse.allSatisfy { $0.status == .needsResponse })
        let dates = viewModel.needsResponse.map(\.date)
        #expect(dates == dates.sorted(by: >))
    }

    @Test func collapsedShowsThreeAndCountsTheRest() async {
        let viewModel = await loadedProfile()

        #expect(viewModel.visibleNeedsResponse == Array(viewModel.needsResponse.prefix(3)))
        #expect(viewModel.hiddenNeedsResponseCount == 2)
    }

    /// "Show 2 more" opens the card in place, so every waiting offer can be answered from Profile.
    @Test func expandingShowsEveryWaitingOffer() async {
        let viewModel = await loadedProfile()

        viewModel.toggleShowsAllNeedsResponse()

        #expect(viewModel.visibleNeedsResponse == viewModel.needsResponse)
        #expect(viewModel.hiddenNeedsResponseCount == 0)
        #expect(viewModel.showsAllNeedsResponse)
    }

    @Test func collapsingGoesBackToThree() async {
        let viewModel = await loadedProfile()

        viewModel.toggleShowsAllNeedsResponse()
        viewModel.toggleShowsAllNeedsResponse()

        #expect(viewModel.visibleNeedsResponse.count == 3)
        #expect(viewModel.hiddenNeedsResponseCount == 2)
    }

    @Test func noWaitingOffersMeansEmptyCard() async {
        let viewModel = await loadedProfile(offerService: MockOfferService())

        #expect(viewModel.needsResponse.isEmpty)
        #expect(viewModel.visibleNeedsResponse.isEmpty)
        #expect(viewModel.hiddenNeedsResponseCount == 0)
    }

    @Test func failedOfferLoadLeavesCardEmpty() async {
        let viewModel = await loadedProfile(offerService: FailingOfferService())

        #expect(viewModel.needsResponse.isEmpty)
        #expect(viewModel.profile != nil)
        #expect(viewModel.didFail == false)
    }

    /// Thomas's flow: answer an offer, come back to Profile, and it's gone.
    @Test func handledOfferLeavesTheCard() async throws {
        let backend = DummyBackend()
        let viewModel = makeProfile(backend: backend, offerService: backend)
        await viewModel.load()
        let first = try #require(viewModel.needsResponse.first)
        guard case .receivedOffer(let offer) = first.destination else {
            Issue.record("A waiting offer should open the Review screen")
            return
        }

        try await backend.declineOffer(id: offer.id)
        await viewModel.load()

        #expect(viewModel.needsResponse.count == 4)
        #expect(!viewModel.needsResponse.contains { $0.id == first.id })
    }

    /// Swiping a row and tapping Decline answers the offer without leaving Profile.
    @Test func declineFromProfileRemovesTheOffer() async throws {
        let viewModel = await loadedProfile()
        let first = try #require(viewModel.needsResponse.first)

        await viewModel.decline(first)

        #expect(viewModel.needsResponse.count == 4)
        #expect(!viewModel.needsResponse.contains { $0.id == first.id })
        #expect(viewModel.declineFailed == false)
    }

    @Test func failedDeclineKeepsTheOfferAndSaysSo() async throws {
        let viewModel = await loadedProfile(offerService: FailingOfferService(base: DummyBackend(), failsReceived: false, failsDecline: true))
        let first = try #require(viewModel.needsResponse.first)

        await viewModel.decline(first)

        #expect(viewModel.needsResponse.contains { $0.id == first.id })
        #expect(viewModel.declineFailed)
    }

    private func loadedProfile(offerService: (any OfferServiceProtocol)? = nil) async -> ProfileViewModel {
        let backend = DummyBackend()
        let viewModel = makeProfile(backend: backend, offerService: offerService ?? backend)
        await viewModel.load()
        return viewModel
    }

    private func makeProfile(backend: DummyBackend, offerService: any OfferServiceProtocol) -> ProfileViewModel {
        ProfileViewModel(
            user: UserSummary(PreviewData.jordan), profileService: backend, safetyService: backend,
            savedSearchService: backend, offerService: offerService
        )
    }
}

/// Forwards to a real offer service, except the calls a test makes fail.
private actor FailingOfferService: OfferServiceProtocol {
    private struct OffersUnavailable: Error {}
    private let base: any OfferServiceProtocol
    private let failsReceived: Bool
    private let failsDecline: Bool

    init(base: any OfferServiceProtocol = MockOfferService(), failsReceived: Bool = true, failsDecline: Bool = false) {
        self.base = base
        self.failsReceived = failsReceived
        self.failsDecline = failsDecline
    }

    func receivedOffers() async throws -> [OfferSummary] {
        if failsReceived { throw OffersUnavailable() }
        return try await base.receivedOffers()
    }

    func declineOffer(id: UUID) async throws {
        if failsDecline { throw OffersUnavailable() }
        try await base.declineOffer(id: id)
    }

    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary { try await base.submitOffer(draft) }
    func acceptOffer(id: UUID) async throws -> OfferSummary { try await base.acceptOffer(id: id) }
    func withdrawOffer(id: UUID) async throws { try await base.withdrawOffer(id: id) }
    func withdrawListing(id: UUID) async throws { try await base.withdrawListing(id: id) }
    func sentOffers() async throws -> [OfferSummary] { try await base.sentOffers() }
    func receivedOffersByListing() async throws -> [ReceivedListing] { try await base.receivedOffersByListing() }
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] { try await base.offers(forListing: listingID) }
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult { try await base.markPassedDown(listingID: listingID) }
}
