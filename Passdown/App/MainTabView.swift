import SwiftUI

struct MainTabView: View {
    @Environment(SessionViewModel.self) private var session
    @Environment(NavigationRouter.self) private var router
    @State private var selectedTab: AppTab = .discover
    @State private var listingEditor: ListingEditorRoute?
    @State private var myListingsRefreshID = UUID()

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.tabs(for: session.role ?? .student)) { tab in
                Tab(value: tab) {
                    tabContent(for: tab)
                } label: {
                    Label {
                        Text(tab.title)
                    } icon: {
                        Image(systemName: tab.systemImage)
                    }
                }
            }
        }
        // Create is a tab button that opens a full-screen flow. TabView keeps its own selection
        // if a binding refuses the change, so the tab is switched back explicitly.
        .onChange(of: selectedTab) { previousTab, newTab in
            guard newTab == .create else { return }
            selectedTab = previousTab
            listingEditor = .new
        }
        // A notification or link picks the tab; that tab pushes the screen.
        .onChange(of: router.pendingRoute, initial: true) { _, route in
            guard let route else { return }
            selectedTab = route.tab
        }
        .environment(\.editListing, ListingEditorAction { listingEditor = .edit($0) })
        .fullScreenCover(item: $listingEditor) { route in
            if let ownerID = session.profile?.id {
                CreateListingView(viewModel: Self.makeCreateListingViewModel(ownerID: ownerID, editing: route.listing)) { listing in
                    listingEditor = nil
                    guard listing != nil else { return }
                    myListingsRefreshID = UUID()
                    selectedTab = .myListings
                    Task { await AppServices.shared.notifications.requestAuthorizationIfNeeded() }
                }
            }
        }
    }

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .discover:
            if let viewer = session.profile {
                DiscoverView(
                    viewModel: DiscoverViewModel(feedService: AppServices.shared.feed, campusService: AppServices.shared.campus, viewerID: viewer.id),
                    viewer: viewer,
                    services: AppServices.shared,
                    onCreate: { listingEditor = .new }
                )
            }
        case .activity:
            if let viewer = session.profile {
                ActivityView(viewModel: ActivityViewModel(offerService: AppServices.shared.offers, chatService: AppServices.shared.chats), viewer: viewer, services: AppServices.shared)
            }
        case .myListings:
            if let viewer = session.profile {
                MyListingsView(
                    viewModel: MyListingsViewModel(listingService: AppServices.shared.listing, offerService: AppServices.shared.offers),
                    viewer: viewer,
                    services: AppServices.shared,
                    refreshID: myListingsRefreshID,
                    onCreate: { listingEditor = .new }
                )
            }
        case .profile:
            if let viewer = session.profile {
                ProfileView(
                    viewModel: ProfileViewModel(user: UserSummary(viewer), profileService: AppServices.shared.publicProfiles, safetyService: AppServices.shared.safety, savedSearchService: AppServices.shared.savedSearches),
                    viewer: viewer,
                    services: AppServices.shared
                )
            }
        case .create:
            // Create opens a full-screen flow instead of showing a tab (see onChange above).
            EmptyView()
        }
    }

    private static func makeCreateListingViewModel(ownerID: UUID, editing listing: Listing?) -> CreateListingViewModel {
        CreateListingViewModel(
            ownerID: ownerID,
            editing: listing,
            listingService: AppServices.shared.listing,
            campusService: AppServices.shared.campus,
            imageProcessor: ImageProcessingService(),
            draftStore: SwiftDataListingDraftStore()
        )
    }
}

/// Which listing the full-screen create flow is open for.
private enum ListingEditorRoute: Identifiable {
    case new
    case edit(Listing)

    var id: UUID? { listing?.id }

    var listing: Listing? {
        guard case .edit(let listing) = self else { return nil }
        return listing
    }
}

@MainActor
private func previewSession() -> SessionViewModel {
    SessionViewModel(authService: MockAuthService(), profileService: MockProfileService())
}

#Preview("Light") { MainTabView().environment(previewSession()).environment(NavigationRouter()) }
#Preview("Dark") { MainTabView().environment(previewSession()).environment(NavigationRouter()).preferredColorScheme(.dark) }
#Preview("XXXL") { MainTabView().environment(previewSession()).environment(NavigationRouter()).dynamicTypeSize(.accessibility5) }
