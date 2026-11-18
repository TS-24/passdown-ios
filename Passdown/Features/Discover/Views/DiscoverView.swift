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
                if viewModel.areFiltersVisible {
                    FilterChipBar(chips: FeedFilter.chips(for: viewer.role).map { FilterChip(value: $0, title: $0.title) }, selection: $viewModel.filter)
                        .padding(.vertical, Spacing.xs)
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
            .onSubmit(of: .search) {
                guard !viewModel.searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                path.append(SearchRoute(query: viewModel.searchText))
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: SearchRoute()) {
                        Label("Describe what you need", systemImage: "sparkles")
                    }
                }
                filterToggle
            }
            .navigationDestination(for: SearchRoute.self) { route in
                SearchFlowView(route: route, services: services)
            }
            .listingDestinations(viewer: viewer, services: services)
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

    private var filterToggle: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                viewModel.areFiltersVisible.toggle()
            } label: {
                Label(viewModel.areFiltersVisible ? "Hide listing filters" : "Show listing filters", systemImage: "line.3.horizontal.decrease")
            }
            .accessibilityAddTraits(viewModel.areFiltersVisible ? .isSelected : [])
        }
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

private struct FeedList: View {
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
private struct FeedSkeleton: View {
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

extension FeedFilter {
    var title: Text {
        switch self {
        case .all: Text("All")
        case .free: Text("Free")
        case .category(let category): Text(category.displayName)
        case .maxPrice(let dollars): Text("Under \(dollars.formatted(.dollars))")
        }
    }
}

@MainActor
private func previewDiscover(_ backend: DummyBackend = DummyBackend()) -> some View {
    DiscoverView(
        viewModel: DiscoverViewModel(feedService: backend, campusService: backend, viewerID: PreviewData.jordan.id),
        viewer: PreviewData.jordan,
        services: AppServices.dummy(),
        onCreate: {}
    )
    .environment(NavigationRouter())
}

#Preview("Light") { previewDiscover() }
#Preview("Dark") { previewDiscover().preferredColorScheme(.dark) }
#Preview("XXXL") { previewDiscover().dynamicTypeSize(.accessibility5) }
