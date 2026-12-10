import Foundation
import Testing
@testable import Passdown

@MainActor
struct MyListingsViewModelTests {
    private func listing(_ title: String, status: ListingStatus, availableUntil: Date = .now.addingTimeInterval(86_400)) -> Listing {
        var listing = PreviewData.fridge
        listing = Listing(
            id: UUID(), ownerID: listing.ownerID, campusID: listing.campusID, title: title, description: "",
            category: .other, condition: .good, options: [.free], priceDollars: nil, bidDeadline: nil,
            availableUntil: availableUntil, pickupAreaID: listing.pickupAreaID, visibility: .campusOnly,
            status: status, createdAt: .now, photos: []
        )
        return listing
    }

    @Test func activeShowsActiveAndReservedOnly() async {
        let service = MockListingService(listings: [
            listing("Lamp", status: .active),
            listing("Fridge", status: .reserved),
            listing("Chair", status: .withdrawn),
            listing("Bins", status: .passedDown),
        ])
        let viewModel = MyListingsViewModel(listingService: service, offerService: MockOfferService())

        await viewModel.load()

        #expect(viewModel.loadState == .loaded)
        #expect(viewModel.activeListings.map(\.title) == ["Lamp", "Fridge"])
        #expect(viewModel.completedListings.map(\.title) == ["Bins"])
    }

    @Test func expiredListingIsFlagged() async {
        let expired = listing("Old rug", status: .active, availableUntil: .now.addingTimeInterval(-60))
        let viewModel = MyListingsViewModel(listingService: MockListingService(listings: [expired]), offerService: MockOfferService())

        await viewModel.load()

        #expect(viewModel.isExpired(expired))
    }

    @Test func daysLeftRoundsUpPartialDays() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let viewModel = MyListingsViewModel(listingService: MockListingService(), offerService: MockOfferService(), now: { now })

        #expect(viewModel.daysLeft(for: listing("Fridge", status: .active, availableUntil: now.addingTimeInterval(2.5 * 86_400))) == 3)
        #expect(viewModel.daysLeft(for: listing("Lamp", status: .active, availableUntil: now.addingTimeInterval(3_600))) == 1)
    }

    @Test func loadFailureOffersRetry() async {
        let viewModel = MyListingsViewModel(listingService: FailingListingService(), offerService: MockOfferService())

        await viewModel.load()

        #expect(viewModel.loadState == .failed)
    }

    @Test func reservedListingAsksIfTheExchangeHappened() async {
        let backend = DummyBackend()
        let viewModel = MyListingsViewModel(listingService: backend, offerService: backend)

        await viewModel.load()

        #expect(viewModel.needsCompletion(PreviewData.desk))
        #expect(!viewModel.needsCompletion(PreviewData.fridge))
    }

    @Test func passedDownMovesToCompleted() async {
        let backend = DummyBackend()
        let viewModel = MyListingsViewModel(listingService: backend, offerService: backend)
        await viewModel.load()

        await viewModel.markPassedDown(PreviewData.desk)

        #expect(viewModel.completedListings.map(\.id).contains(PreviewData.desk.id))
        #expect(!viewModel.activeListings.map(\.id).contains(PreviewData.desk.id))
        #expect(viewModel.passedDownResult?.exchangeCount == 2)
    }
}

private struct FailingListingService: ListingServiceProtocol {
    func createListing(_ draft: ListingDraft) async throws -> Listing { throw URLError(.notConnectedToInternet) }
    func updateListing(_ draft: ListingDraft) async throws -> Listing { throw URLError(.notConnectedToInternet) }
    func myListings() async throws -> [Listing] { throw URLError(.notConnectedToInternet) }
    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String { throw URLError(.notConnectedToInternet) }
    func photoURLs(for storagePaths: [String]) async throws -> [String: URL] { throw URLError(.notConnectedToInternet) }
    func deletePhotos(paths: [String]) async throws { throw URLError(.notConnectedToInternet) }
}
