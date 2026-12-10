import Foundation
import Testing
@testable import Passdown

private func result(_ title: String, options: [ExchangeOption], price: Int? = nil, availableFor days: Double = 3) -> SearchResult {
    let listing = Listing(
        id: UUID(), ownerID: UUID(), campusID: PreviewData.campusID, title: title, description: "",
        category: .other, condition: .good, options: options, priceDollars: price, bidDeadline: nil,
        availableUntil: .now.addingTimeInterval(days * 86_400), pickupAreaID: PreviewData.northCampus.id,
        visibility: .campusOnly, status: .active, createdAt: .now, photos: []
    )
    return SearchResult(listing: FeedListing(listing: listing, seller: UserSummary(PreviewData.ava)), reason: "")
}

@MainActor
struct SearchViewModelTests {
    private let results = [
        result("Fridge", options: [.sell, .trade], price: 30),
        result("Lamp", options: [.trade]),
        result("Bins", options: [.free]),
        result("Chair", options: [.sell], price: 15, availableFor: 12),
    ]

    @Test func willTradeChipFiltersLocally() async {
        let service = SpySearchService(response: SearchResponse(query: "q", intent: SearchIntent(), results: results, isKeywordFallback: false))
        let viewModel = SearchViewModel(query: "q", searchService: service)
        await viewModel.search()

        viewModel.toggle(.willTrade)

        #expect(viewModel.visibleResults.map(\.listing.listing.title) == ["Fridge", "Lamp"])
        #expect(await service.queries.count == 1)
    }

    @Test func under20ChipExcludesNilPriceUnlessFree() async {
        let viewModel = SearchViewModel(query: "q", searchService: SpySearchService(response: SearchResponse(query: "q", intent: SearchIntent(), results: results, isKeywordFallback: false)))
        await viewModel.search()

        viewModel.toggle(.under20)

        #expect(viewModel.visibleResults.map(\.listing.listing.title) == ["Bins", "Chair"])
    }

    @Test func pickupThisWeekKeepsSoonerDeadlines() async {
        let viewModel = SearchViewModel(query: "q", searchService: SpySearchService(response: SearchResponse(query: "q", intent: SearchIntent(), results: results, isKeywordFallback: false)))
        await viewModel.search()

        viewModel.toggle(.pickupThisWeek)

        #expect(!viewModel.visibleResults.map(\.listing.listing.title).contains("Chair"))
    }

    @Test func fallbackShowsKeywordNote() async {
        let viewModel = SearchViewModel(query: "q", searchService: SpySearchService(response: SearchResponse(query: "q", intent: SearchIntent(), results: results, isKeywordFallback: true)))

        await viewModel.search()

        guard case .loaded(let response) = viewModel.state else {
            Issue.record("Search didn't load")
            return
        }
        #expect(response.isKeywordFallback)
    }
}

@MainActor
struct PreselectedOfferTests {
    @Test func preselectedItemsAreSelected() async throws {
        let backend = DummyBackend()
        let bookshelf = try await backend.listing(id: DummySeed.Listings.bookshelfID)
        let viewModel = OfferBuilderViewModel(
            listing: bookshelf, bidderID: PreviewData.jordan.id, offerService: backend, listingService: backend,
            preselectedItemIDs: [PreviewData.fridge.id]
        )

        await viewModel.load()

        #expect(viewModel.selectedItemIDs == [PreviewData.fridge.id])
        #expect(viewModel.equation.items.map(\.id) == [PreviewData.fridge.id])
    }
}

/// The dummy backend's rule-based stand-in for AI search and trade matching.
struct DummyBackendSearchTests {
    private func signIn(_ backend: DummyBackend, as name: String) async throws {
        _ = try await backend.signIn(email: "\(name)@\(DummySeed.campusDomain)", password: "password")
    }

    @Test func parsesIntentIntoFilters() {
        let intent = DummySearchEngine.parse("cheap mini fridge I can pick up near North Campus this week", campus: DummySeed.campus)

        #expect(intent.keywords.contains("fridge"))
        #expect(intent.categories == [.appliances])
        #expect(intent.maxPriceDollars == DummySearchEngine.cheapCeiling)
        #expect(intent.pickupAreaIDs == [PreviewData.northCampus.id])
        #expect(intent.availableWithinDays == 7)
        #expect(DummySearchEngine.parse("anything under $20 that's free", campus: DummySeed.campus).maxPriceDollars == 20)
    }

    @Test func clothingWordsPointAtClothing() {
        #expect(DummySearchEngine.parse("a warm winter jacket", campus: DummySeed.campus).categories == [.clothing])
    }

    @Test func fridgeSearchReturnsFridgesWithReasons() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "noah")

        let response = try await backend.search("cheap mini fridge I can pick up near North Campus this week")

        let fridge = try #require(response.results.first { $0.listing.listing.title == "Mini fridge, 3.1 cu ft" })
        #expect(fridge.reason.contains("$30"))
        #expect(fridge.reason.contains("North Campus"))
        #expect(!response.results.contains { $0.listing.seller.id == DummySeed.Cast.noah.id }, "Search shouldn't return your own listings")
    }

    @Test func freeOrCheapFurnitureReturnsOnlyThat() async throws {
        let response = try await DummyBackend().search("free or cheap furniture")

        #expect(!response.results.isEmpty)
        #expect(response.results.allSatisfy { result in
            let listing = result.listing.listing
            return listing.category == .furniture && (listing.options.contains(.free) || (listing.priceDollars ?? .max) <= DummySearchEngine.cheapCeiling)
        })
    }

    @Test func searchExcludesBlockedSellers() async throws {
        let backend = DummyBackend()
        try await backend.report(ReportDraft(targetUserID: DummySeed.Cast.marcus.id, reason: .suspectedScam, alsoBlock: true))

        let response = try await backend.search("desk lamp")

        #expect(!response.results.contains { $0.listing.seller.id == DummySeed.Cast.marcus.id })
    }

    @Test func communityCallerGetsSharedOnly() async throws {
        let backend = DummyBackend()
        _ = try await backend.signIn(email: DummySeed.Cast.lindaEmail, password: "correct horse")

        let response = try await backend.search("anything free or cheap")

        #expect(response.results.allSatisfy { $0.listing.listing.visibility == .campusPlusCommunity })
    }

    @Test func tradeMatchesUseSellerInterests() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "marcus")

        let matches = try await backend.tradeMatches(for: DummySeed.Listings.lampID)

        let bookshelf = try #require(matches.first { $0.id == DummySeed.Listings.bookshelfID })
        #expect(bookshelf.reason == "Seller accepts desk items and lighting")
        #expect(matches.allSatisfy { $0.listing.seller.id != DummySeed.Cast.marcus.id }, "Own listings aren't trade matches")
        #expect(matches.allSatisfy { $0.listing.listing.options.contains(.trade) }, "Only trade-friendly listings match")
    }
}

private actor SpySearchService: SearchServiceProtocol {
    private(set) var queries: [String] = []
    private let response: SearchResponse

    init(response: SearchResponse) {
        self.response = response
    }

    func search(_ query: String) async throws -> SearchResponse {
        queries.append(query)
        return response
    }

    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] { [] }
}
