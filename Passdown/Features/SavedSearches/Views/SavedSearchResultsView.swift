import SwiftUI

/// A saved search run again: Discover's feed with its words and filters applied.
struct SavedSearchResultsView: View {
    @StateObject private var viewModel: DiscoverViewModel
    private let title: String
    private let services: AppServices

    init(search: SavedSearch, viewerID: UUID, services: AppServices) {
        _viewModel = StateObject(wrappedValue: DiscoverViewModel(
            feedService: services.feed, campusService: services.campus, savedSearchService: services.savedSearches,
            viewerID: viewerID, request: search.request
        ))
        title = search.summary
        self.services = services
    }

    var body: some View {
        results
            .frame(maxHeight: .infinity)
            .background(Color.canvas)
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $viewModel.reportedListing) { item in
                ReportView(
                    viewModel: ReportViewModel(target: item.seller, listingID: item.id, safetyService: services.safety),
                    onFinished: { Task { await viewModel.load() } }
                )
            }
            .task { await viewModel.load() }
    }

    @ViewBuilder
    private var results: some View {
        switch viewModel.loadState {
        case .loading where viewModel.items.isEmpty:
            FeedSkeleton()
        case .failed where viewModel.items.isEmpty:
            StateView(kind: .error, title: "Couldn't load listings", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case _ where viewModel.items.isEmpty:
            StateView(kind: .empty, title: "No matches right now", message: "New listings that match will count up on Saved searches.", systemImage: "magnifyingglass")
        default:
            FeedList(viewModel: viewModel)
        }
    }
}

#Preview("Light") {
    NavigationStack {
        SavedSearchResultsView(
            search: SavedSearch(
                id: UUID(), userID: PreviewData.jordan.id, query: "", filters: FeedFilters(category: .furniture, maxPrice: 20),
                newMatchCount: 3, createdAt: .now, lastCheckedAt: .now
            ),
            viewerID: PreviewData.jordan.id, services: AppServices.dummy()
        )
    }
}

#Preview("No matches, XXXL") {
    NavigationStack {
        SavedSearchResultsView(
            search: SavedSearch(
                id: UUID(), userID: PreviewData.jordan.id, query: "canoe", filters: FeedFilters(),
                newMatchCount: 0, createdAt: .now, lastCheckedAt: .now
            ),
            viewerID: PreviewData.jordan.id, services: AppServices.dummy()
        )
    }
    .dynamicTypeSize(.accessibility5)
}
