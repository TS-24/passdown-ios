import Combine
import Foundation
import OSLog

/// Who can see one of my listings: Campus Only or Campus + Community.
@MainActor
final class VisibilityViewModel: ObservableObject {
    @Published var selection: ListingVisibility
    @Published private(set) var isSaving = false
    @Published private(set) var didFailToSave = false
    @Published private(set) var savedListing: Listing?

    let listing: FeedListing
    private let communityService: CommunityServiceProtocol

    init(listing: FeedListing, communityService: CommunityServiceProtocol) {
        self.listing = listing
        self.communityService = communityService
        selection = listing.listing.visibility
    }

    var hasChanges: Bool {
        selection != listing.listing.visibility
    }

    func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        didFailToSave = false
        do {
            savedListing = try await communityService.setVisibility(selection, listingID: listing.id)
        } catch {
            Logger.network.error("Saving visibility failed: \(error.localizedDescription, privacy: .private)")
            didFailToSave = true
        }
    }
}
