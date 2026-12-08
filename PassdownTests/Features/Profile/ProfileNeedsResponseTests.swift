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

    @Test func previewShowsThreeAndCountsTheRest() async {
        let viewModel = await loadedProfile()

        #expect(viewModel.needsResponsePreview.count == 3)
        #expect(viewModel.needsResponsePreview == Array(viewModel.needsResponse.prefix(3)))
        #expect(viewModel.needsResponseOverflowCount == 2)
    }

    @Test func noWaitingOffersMeansEmptyCard() async {
        let viewModel = await loadedProfile(offerService: MockOfferService())

        #expect(viewModel.needsResponse.isEmpty)
        #expect(viewModel.needsResponsePreview.isEmpty)
        #expect(viewModel.needsResponseOverflowCount == 0)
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

/// Received offers can't be loaded; everything else behaves like an empty account.
private actor FailingOfferService: OfferServiceProtocol {
    private struct OffersUnavailable: Error {}
    private let empty = MockOfferService()

    func receivedOffers() async throws -> [OfferSummary] { throw OffersUnavailable() }
    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary { try await empty.submitOffer(draft) }
    func acceptOffer(id: UUID) async throws -> OfferSummary { try await empty.acceptOffer(id: id) }
    func declineOffer(id: UUID) async throws { try await empty.declineOffer(id: id) }
    func withdrawOffer(id: UUID) async throws { try await empty.withdrawOffer(id: id) }
    func withdrawListing(id: UUID) async throws { try await empty.withdrawListing(id: id) }
    func sentOffers() async throws -> [OfferSummary] { try await empty.sentOffers() }
    func receivedOffersByListing() async throws -> [ReceivedListing] { try await empty.receivedOffersByListing() }
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] { try await empty.offers(forListing: listingID) }
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult { try await empty.markPassedDown(listingID: listingID) }
}
