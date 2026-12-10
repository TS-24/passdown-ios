import Foundation
import Testing
@testable import Passdown

@MainActor
struct DiscoverViewModelTests {
    private func item(_ title: String, createdAt: Date = .now) -> FeedListing {
        var listing = PreviewData.fridge
        listing = Listing(
            id: UUID(), ownerID: listing.ownerID, campusID: listing.campusID, title: title, description: "",
            category: .other, condition: .good, options: [.free], priceDollars: nil, bidDeadline: nil,
            availableUntil: .now.addingTimeInterval(86_400), pickupAreaID: listing.pickupAreaID,
            visibility: .campusOnly, status: .active, createdAt: createdAt, photos: []
        )
        return FeedListing(listing: listing, seller: UserSummary(PreviewData.jordan))
    }

    private func makeViewModel(_ service: SpyFeedService) -> DiscoverViewModel {
        DiscoverViewModel(feedService: service, campusService: MockCampusService(), savedSearchService: DummyBackend(), viewerID: PreviewData.jordan.id, searchDebounce: .milliseconds(50))
    }

    /// "futon" plus Furniture, $40 or less, and Fair go to the feed as one request.
    @Test func searchTermAndFiltersCombine() async {
        let service = SpyFeedService()
        let viewModel = makeViewModel(service)

        viewModel.searchText = "futon"
        viewModel.filters = FeedFilters(category: .furniture, maxPrice: 40, condition: .fair)
        await viewModel.pendingLoad?.value

        let request = await service.requests.last
        #expect(request?.query == "futon")
        #expect(request?.filters == FeedFilters(category: .furniture, maxPrice: 40, condition: .fair))
    }

    @Test func clearingOneFilterKeepsTheOthers() async {
        let service = SpyFeedService()
        let viewModel = makeViewModel(service)

        viewModel.filters = FeedFilters(category: .furniture, maxPrice: 40, condition: .fair)
        viewModel.filters.condition = nil
        await viewModel.pendingLoad?.value

        #expect(await service.requests.last?.filters == FeedFilters(category: .furniture, maxPrice: 40))
        #expect(viewModel.filters.activeCount == 2)
    }

    @Test func searchIsDebounced() async {
        let service = SpyFeedService()
        let viewModel = makeViewModel(service)

        viewModel.searchText = "f"
        viewModel.searchText = "fr"
        viewModel.searchText = "fri"
        await viewModel.pendingLoad?.value

        let requests = await service.requests
        #expect(requests.count == 1)
        #expect(requests.last?.query == "fri")
    }

    @Test func paginationAppendsAndStopsAtEnd() async {
        let first = [item("Lamp"), item("Chair")]
        let service = SpyFeedService(pages: [
            FeedPage(items: first, nextCursor: first.last?.cursor),
            FeedPage(items: [item("Bins")], nextCursor: nil),
        ])
        let viewModel = makeViewModel(service)

        await viewModel.load()
        #expect(viewModel.hasMore)
        await viewModel.loadMore()
        await viewModel.loadMore()

        #expect(viewModel.items.map(\.listing.title) == ["Lamp", "Chair", "Bins"])
        #expect(!viewModel.hasMore)
        let requests = await service.requests
        #expect(requests.count == 2)
        #expect(requests.last?.cursor == first.last?.cursor)
    }

    @Test func errorStateOffersRetry() async {
        let service = SpyFeedService(error: URLError(.notConnectedToInternet))
        let viewModel = makeViewModel(service)

        await viewModel.load()
        #expect(viewModel.loadState == .failed)

        await service.setError(nil)
        await viewModel.load()
        #expect(viewModel.loadState == .loaded)
    }
}

private actor SpyFeedService: FeedServiceProtocol {
    private(set) var requests: [FeedRequest] = []
    private var pages: [FeedPage]
    private var error: Error?

    init(pages: [FeedPage] = [], error: Error? = nil) {
        self.pages = pages
        self.error = error
    }

    func setError(_ error: Error?) {
        self.error = error
    }

    func feed(_ request: FeedRequest) async throws -> FeedPage {
        requests.append(request)
        if let error { throw error }
        return pages.isEmpty ? FeedPage(items: [], nextCursor: nil) : pages.removeFirst()
    }

    func listing(id: UUID) async throws -> FeedListing {
        throw URLError(.fileDoesNotExist)
    }

    @MainActor @Test func saveSearchKeepsTheWordsAndFilters() async throws {
        let backend = DummyBackend()
        let viewModel = DiscoverViewModel(feedService: backend, campusService: backend, savedSearchService: backend, viewerID: PreviewData.jordan.id)
        viewModel.searchText = " lamp "
        viewModel.filters.category = .decor
        #expect(!viewModel.isCurrentSearchSaved)

        await viewModel.saveSearch()

        #expect(viewModel.isCurrentSearchSaved)
        let saved = try #require(try await backend.savedSearches().first)
        #expect(saved.query == "lamp")
        #expect(saved.filters == FeedFilters(category: .decor))
        #expect(saved.summary == "Lamp · Decor")
    }
}
