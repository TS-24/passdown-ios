import Foundation
import Testing
@testable import Passdown

@MainActor
struct ListingDetailViewModelTests {
    private func makeViewModel(_ listingID: UUID, backend: DummyBackend) async throws -> ListingDetailViewModel {
        ListingDetailViewModel(
            item: try await backend.listing(id: listingID),
            viewerID: PreviewData.jordan.id,
            feedService: backend,
            offerService: backend,
            campusService: backend
        )
    }

    @Test func claimSendsRequestToSeller() async throws {
        let viewModel = try await makeViewModel(DummySeed.Listings.caddyID, backend: DummyBackend())

        await viewModel.claim()

        #expect(viewModel.myOffer?.offer.kind == .claim)
        #expect(viewModel.myOffer?.offer.status == .pending)
    }

    @Test func buyRequestSendsAskingPrice() async throws {
        let viewModel = try await makeViewModel(DummySeed.Listings.chairID, backend: DummyBackend())

        await viewModel.requestToBuy()

        #expect(viewModel.myOffer?.offer.kind == .buy)
        #expect(viewModel.myOffer?.offer.cashDollars == 15)
    }

    @Test func refreshFindsMyExistingOffer() async throws {
        let viewModel = try await makeViewModel(DummySeed.Listings.bookshelfID, backend: DummyBackend())

        await viewModel.refresh()

        #expect(viewModel.myOffer?.id == DummySeed.Offers.jordanMonitorOnBookshelf)
        #expect(viewModel.campus?.name == "Northlake University")
    }
}
