import SwiftUI

extension View {
    /// Registers the screens any tab can push from a listing: its detail, a seller's profile, an Offer Board, and a chat.
    func listingDestinations(viewer: Profile, services: AppServices) -> some View {
        navigationDestination(for: FeedListing.self) { item in
            ListingDetailView(
                viewModel: ListingDetailViewModel(
                    item: item,
                    viewerID: viewer.id,
                    viewerRole: viewer.role,
                    feedService: services.feed,
                    offerService: services.offers,
                    campusService: services.campus,
                    notificationService: services.notifications
                ),
                services: services
            )
        }
        .navigationDestination(for: UserSummary.self) { user in
            PublicProfileView(viewModel: PublicProfileViewModel(user: user, service: services.publicProfiles), services: services)
        }
        .navigationDestination(for: OfferBoardRoute.self) { route in
            OfferBoardView(viewModel: OfferBoardViewModel(listing: route.listing, offerService: services.offers), services: services)
        }
        .navigationDestination(for: ChatRoute.self) { route in
            ChatLoaderView(route: route, viewerID: viewer.id, services: services)
        }
        .navigationDestination(for: Route.self) { route in
            RouteDestination(route: route, viewer: viewer, services: services)
        }
    }
}

/// A screen opened from a notification or link, loaded by ID.
private struct RouteDestination: View {
    let route: Route
    let viewer: Profile
    let services: AppServices

    var body: some View {
        switch route {
        case .chat(let chatID):
            ChatLoaderView(route: .chat(chatID), viewerID: viewer.id, services: services)
        case .listing(let listingID):
            LinkedListing(listingID: listingID, services: services) { item in
                ListingDetailView(
                    viewModel: ListingDetailViewModel(
                        item: item, viewerID: viewer.id, viewerRole: viewer.role, feedService: services.feed, offerService: services.offers,
                        campusService: services.campus, notificationService: services.notifications
                    ),
                    services: services
                )
            }
        case .offerBoard(let listingID):
            LinkedListing(listingID: listingID, services: services) { item in
                OfferBoardView(viewModel: OfferBoardViewModel(listing: item, offerService: services.offers), services: services)
            }
        case .offerDetail:
            // Activity turns this into its own sent-offer screen before pushing.
            StateView(kind: .empty, title: "Open this offer from Activity", systemImage: "tray")
        case .savedSearch:
            SavedSearchesView(
                viewModel: SavedSearchesViewModel(savedSearchService: services.savedSearches, notificationService: services.notifications),
                services: services
            )
        }
    }
}

private struct LinkedListing<Content: View>: View {
    @StateObject private var viewModel: ListingLoaderViewModel
    private let content: (FeedListing) -> Content

    init(listingID: UUID, services: AppServices, @ViewBuilder content: @escaping (FeedListing) -> Content) {
        _viewModel = StateObject(wrappedValue: ListingLoaderViewModel(listingID: listingID, feedService: services.feed))
        self.content = content
    }

    var body: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().task { await viewModel.load() }
        case .failed:
            StateView(kind: .error, title: "This listing isn't available", message: "It may have been withdrawn.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case .loaded(let item):
            content(item)
        }
    }
}
