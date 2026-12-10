import Foundation
import Testing
@testable import Passdown

/// Live mode runs search and saved searches on a placeholder until their Firebase services exist.
/// Every screen they reach says so plainly instead of blaming the connection.
@MainActor
struct NotBuiltYetMessageTests {
    private let offline = OfflineSearchService()

    @Test func failureReasonTellsNotBuiltFromOtherErrors() {
        #expect(FailureReason(BackendError.notBuiltYet) == .notBuiltYet)
        #expect(FailureReason(URLError(.notConnectedToInternet)) == .other)
    }

    @Test func searchSaysNotBuiltYet() async {
        let viewModel = SearchViewModel(query: "desk lamp", searchService: BackendNotBuiltService())

        await viewModel.search()

        #expect(viewModel.state == .failed(.notBuiltYet))
    }

    @Test func searchStillBlamesTheConnectionWhenOffline() async {
        let viewModel = SearchViewModel(query: "desk lamp", searchService: offline)

        await viewModel.search()

        #expect(viewModel.state == .failed(.other))
    }

    @Test func savingASearchSaysNotBuiltYet() async {
        let viewModel = SearchViewModel(query: "desk lamp", searchService: DummyBackend(), savedSearchService: BackendNotBuiltService())

        await viewModel.saveSearch()

        #expect(!viewModel.isSaved)
        #expect(viewModel.saveFailure == .notBuiltYet)
    }

    @Test func tradeMatchesSayNotBuiltYet() async {
        let item = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
        let viewModel = TradeMatchesViewModel(item: item, searchService: BackendNotBuiltService())

        await viewModel.load()

        #expect(viewModel.state == .failed(.notBuiltYet))
    }

    @Test func savedSearchesSayNotBuiltYet() async {
        let viewModel = SavedSearchesViewModel(savedSearchService: BackendNotBuiltService())

        await viewModel.load()

        #expect(viewModel.loadState == .failed(.notBuiltYet))
    }

    @Test func deletingASavedSearchSaysNotBuiltYet() async {
        let viewModel = SavedSearchesViewModel(savedSearchService: BackendNotBuiltService())
        let search = SavedSearch(id: UUID(), userID: PreviewData.jordan.id, query: "desk lamp", filters: FeedFilters(), newMatchCount: 0, createdAt: .now, lastCheckedAt: .now)

        await viewModel.delete(search)

        #expect(viewModel.actionFailure == .notBuiltYet)
    }
}

private struct OfflineSearchService: SearchServiceProtocol {
    func search(_ query: String) async throws -> SearchResponse { throw URLError(.notConnectedToInternet) }
    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] { throw URLError(.notConnectedToInternet) }
}
