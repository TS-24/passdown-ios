import Foundation

/// Phone sign-up, the identity check stand-in, and per-listing visibility.
extension DummyBackend: CommunityServiceProtocol {
    func sendPhoneCode(to phone: String) async throws {}

    /// Any 6-digit code works. A seeded number signs in as that person; a new one goes to name setup.
    func verifyPhoneCode(phone: String, code: String) async throws -> Profile? {
        let userID = phones[phone] ?? UUID()
        phones[phone] = userID
        currentUserID = userID
        return profiles[userID]
    }

    func completeCommunityProfile(firstName: String, lastInitial: String) async throws -> Profile {
        guard let currentUserID else { throw DummyBackendError.notSignedIn }
        let profile = Profile(
            id: currentUserID, campusID: campus.id, role: .community, firstName: firstName,
            lastInitial: lastInitial, classYear: nil, verification: .unverified
        )
        profiles[currentUserID] = profile
        return profile
    }

    func completeIdentityCheck(result: IdentityCheckResult) async throws -> Profile {
        let member = try requireCurrentUser()
        let verification: Profile.Verification = switch result {
        case .approved: .community
        case .pending: .pending
        case .declined: .failed
        }
        let updated = Profile(
            id: member.id, campusID: member.campusID, role: member.role, firstName: member.firstName,
            lastInitial: member.lastInitial, classYear: member.classYear, verification: verification
        )
        profiles[member.id] = updated
        return updated
    }

    func refreshIdentityStatus() async throws -> Profile {
        try requireCurrentUser()
    }

    /// Switching back to Campus Only closes community members' pending offers, so nobody holds an offer
    /// on a listing they can no longer see.
    func setVisibility(_ visibility: ListingVisibility, listingID: UUID) async throws -> Listing {
        let owner = try requireCurrentUser()
        let index = try listingIndex(listingID)
        guard listings[index].ownerID == owner.id else { throw DummyBackendError.notFound }
        let wasShared = listings[index].visibility == .campusPlusCommunity
        listings[index].visibility = visibility
        if visibility == .campusPlusCommunity && !wasShared {
            countNewMatches(for: listings[index])
        }
        if visibility == .campusOnly {
            for offerIndex in offers.indices where offers[offerIndex].listingID == listingID && offers[offerIndex].status == .pending {
                if profiles[offers[offerIndex].bidderID]?.role == .community {
                    offers[offerIndex].status = .closed
                }
            }
        }
        return listings[index]
    }

    /// The plan's listing RLS: students see their campus; verified community members see only shared listings.
    func isVisible(_ listing: Listing) -> Bool {
        guard let viewer = currentUserID.flatMap({ profiles[$0] }) else { return true }
        return isVisible(listing, to: viewer)
    }

    func isVisible(_ listing: Listing, to viewer: Profile) -> Bool {
        guard viewer.role == .community else { return true }
        return viewer.verification == .community && listing.visibility == .campusPlusCommunity
    }
}
