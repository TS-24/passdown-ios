import SwiftUI

/// The campus feed. Detail screens push onto its stack.
struct DiscoverView: View {
    @StateObject private var viewModel: DiscoverViewModel
    @Environment(NavigationRouter.self) private var router
    @State private var path = NavigationPath()
    private let viewer: Profile
    private let services: AppServices
    private let onCreate: () -> Void

    init(viewModel: @autoclosure @escaping () -> DiscoverViewModel, viewer: Profile, services: AppServices, onCreate: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.viewer = viewer
        self.services = services
        self.onCreate = onCreate
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                DiscoverFilterBar(filters: $viewModel.filters)
                    .padding(.vertical, Spacing.xs)
                if viewModel.isSearching {
                    SaveSearchRow(viewModel: viewModel)
                }
                if viewer.role == .community {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Shared nearby").font(.passdownTitle2).accessibilityAddTraits(.isHeader)
                        Text("Listings students opened to verified community members.")
                            .font(.passdownFootnote)
                            .foregroundStyle(Color.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.md)
                }
                DiscoverFeed(viewModel: viewModel, onCreate: onCreate)
                    .frame(maxHeight: .infinity)
            }
            .background(Color.canvas)
            .navigationTitle(Text(AppTab.discover.title))
            .searchable(
                text: $viewModel.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                // Short enough not to clip at the largest text sizes.
                prompt: Text("Search listings")
            )
            .toolbar {
                if services.isAISearchAvailable {
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink(value: SearchRoute()) {
                            Label("Describe what you need", systemImage: "sparkles")
                        }
                    }
                }
            }
            .navigationDestination(for: SearchRoute.self) { route in
                SearchFlowView(route: route, services: services)
            }
            .listingDestinations(viewer: viewer, services: services)
            .alert(
                "Couldn't save this search",
                isPresented: Binding(get: { viewModel.saveSearchFailure != nil }, set: { if !$0 { viewModel.saveSearchFailure = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check your connection and try again.")
            }
            .fullScreenCover(item: $viewModel.reportedListing) { item in
                ReportView(
                    viewModel: ReportViewModel(target: item.seller, listingID: item.id, safetyService: services.safety),
                    onFinished: { Task { await viewModel.load() } }
                )
            }
            .task {
                guard viewModel.items.isEmpty else { return }
                await viewModel.load()
            }
            .onChange(of: router.pendingRoute, initial: true) { _, route in
                guard let route, route.tab == .discover, let linked = router.consume() else { return }
                path.append(linked)
            }
        }
    }
}

/// Under the filters rather than in the toolbar, which iOS hides while the search field is active.
private struct SaveSearchRow: View {
    @ObservedObject var viewModel: DiscoverViewModel

    var body: some View {
        HStack {
            Text("Get new matches counted on Saved searches")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
            Spacer(minLength: Spacing.sm)
            Button { Task { await viewModel.saveSearch() } } label: {
                if viewModel.isCurrentSearchSaved {
                    Label("Saved", systemImage: "bookmark.fill")
                } else {
                    Label("Save search", systemImage: "bookmark")
                }
            }
            .font(.passdownSubheadlineEmphasized)
            .frame(minHeight: Size.minTapTarget)
            .disabled(viewModel.isCurrentSearchSaved)
        }
        .padding(.horizontal, Spacing.md)
    }
}

private struct DiscoverFeed: View {
    @ObservedObject var viewModel: DiscoverViewModel
    let onCreate: () -> Void

    var body: some View {
        switch viewModel.loadState {
        case .loading where viewModel.items.isEmpty:
            FeedSkeleton()
        case .failed where viewModel.items.isEmpty:
            StateView(kind: .error, title: "Couldn't load listings", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case _ where viewModel.items.isEmpty && viewModel.isSearching:
            StateView(kind: .empty, title: "No matches", message: "Try another word or clear the filters.", systemImage: "magnifyingglass", actionTitle: "Clear filters") {
                viewModel.clearSearch()
            }
        case _ where viewModel.items.isEmpty:
            StateView(kind: .empty, title: "Nothing here yet", message: "Be the first to pass something down.", systemImage: "shippingbox", actionTitle: "Create listing", action: onCreate)
        default:
            FeedList(viewModel: viewModel)
        }
    }
}

struct FeedList: View {
    @ObservedObject var viewModel: DiscoverViewModel

    var body: some View {
        let formatter = DeadlineFormatter(timeZone: viewModel.campus?.timeZone ?? .current)
        ScrollView {
            LazyVStack(spacing: Spacing.sm) {
                ForEach(viewModel.items) { item in
                    NavigationLink(value: item) {
                        ListingCard(item: item, deadlineFormatter: formatter)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if item.seller.id != viewModel.viewerID {
                            Button("Report listing", systemImage: "flag") { viewModel.reportedListing = item }
                        }
                    }
                    .task { await viewModel.loadMoreIfNeeded(after: item) }
                }
                if viewModel.isLoadingMore {
                    ProgressView().padding(Spacing.md)
                }
            }
            .padding(Spacing.md)
        }
        .refreshable { await viewModel.load() }
    }
}

/// Placeholder cards while the first page loads.
struct FeedSkeleton: View {
    private static let placeholderCount = 2

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.sm) {
                ForEach(0..<Self.placeholderCount, id: \.self) { _ in
                    ListingCard(
                        item: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)),
                        deadlineFormatter: DeadlineFormatter(timeZone: .current)
                    )
                }
            }
            .padding(Spacing.md)
        }
        .redacted(reason: .placeholder)
        .disabled(true)
        .accessibilityLabel(Text("Loading listings"))
    }
}

/// Category, price, and condition, combined with the search term. Each set filter shows its value and its own clear button.
private struct DiscoverFilterBar: View {
    @Binding var filters: FeedFilters

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
                FilterPill(title: "Category", value: filters.category.map { Text($0.displayName) }, onClear: { filters.category = nil }) {
                    Picker(selection: $filters.category) {
                        ForEach(ListingCategory.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                    } label: {
                        Text("Category")
                    }
                }
                FilterPill(title: "Price", value: filters.maxPrice.map(Self.priceText), onClear: { filters.maxPrice = nil }) {
                    Picker(selection: $filters.maxPrice) {
                        ForEach(FeedFilters.priceChoices, id: \.self) { Self.priceText($0).tag(Optional($0)) }
                    } label: {
                        Text("Price")
                    }
                }
                FilterPill(title: "Condition", value: filters.condition.map { Text($0.displayName) }, onClear: { filters.condition = nil }) {
                    Picker(selection: $filters.condition) {
                        ForEach(ItemCondition.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
                    } label: {
                        Text("Condition")
                    }
                }
                if filters.activeCount >= 2 {
                    Button("Clear all") { filters = FeedFilters() }
                        .font(.passdownSubheadlineEmphasized)
                        .frame(minHeight: Size.minTapTarget)
                }
            }
            .padding(.horizontal, Spacing.md)
        }
        .scrollIndicators(.hidden)
    }

    private static func priceText(_ dollars: Int) -> Text {
        Text(verbatim: FeedFilters.priceDescription(dollars))
    }
}

@MainActor
private func previewDiscover(_ backend: DummyBackend = DummyBackend()) -> some View {
    DiscoverView(
        viewModel: DiscoverViewModel(feedService: backend, campusService: backend, savedSearchService: backend, viewerID: PreviewData.jordan.id),
        viewer: PreviewData.jordan,
        services: AppServices.dummy(),
        onCreate: {}
    )
    .environment(NavigationRouter())
}

#Preview("Light") { previewDiscover() }
#Preview("Dark") { previewDiscover().preferredColorScheme(.dark) }
#Preview("XXXL") { previewDiscover().dynamicTypeSize(.accessibility5) }
