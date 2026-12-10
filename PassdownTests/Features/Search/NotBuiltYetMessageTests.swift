import Foundation
import Testing
@testable import Passdown

/// Live mode has no AI search, so its screen says so plainly instead of blaming the connection.
@MainActor
struct NotBuiltYetMessageTests {
    private let offline = OfflineSearchService()

    @Test func failureReasonTellsNotBuiltFromOtherErrors() {
        #expect(FailureReason(BackendError.notBuiltYet) == .notBuiltYet)
        #expect(FailureReason(URLError(.notConnectedToInternet)) == .other)
    }

    @Test func searchSaysNotBuiltYet() async {
        let viewModel = SearchViewModel(query: "desk lamp", searchService: AISearchNotBuiltService())

        await viewModel.search()

        #expect(viewModel.state == .failed(.notBuiltYet))
    }

    @Test func searchStillBlamesTheConnectionWhenOffline() async {
        let viewModel = SearchViewModel(query: "desk lamp", searchService: offline)

        await viewModel.search()

        #expect(viewModel.state == .failed(.other))
    }
}

private struct OfflineSearchService: SearchServiceProtocol {
    func search(_ query: String) async throws -> SearchResponse { throw URLError(.notConnectedToInternet) }
    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] { throw URLError(.notConnectedToInternet) }
}

/// What live mode's search service answers for AI search.
private struct AISearchNotBuiltService: SearchServiceProtocol {
    func search(_ query: String) async throws -> SearchResponse { throw BackendError.notBuiltYet }
    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] { [] }
}
