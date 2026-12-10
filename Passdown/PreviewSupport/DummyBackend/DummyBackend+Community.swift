import Foundation

/// Invites, joining as a community member, and per-listing visibility.
extension DummyBackend: CommunityServiceProtocol {
    func invitePreview(code: String) async throws -> InvitePreview {
        let invite = try openInvite(code)
        guard let inviter = profiles[invite.inviterID] else { throw CommunityError.inviteNotFound }
        return InvitePreview(code: code, inviterName: "\(inviter.firstName) \(inviter.lastInitial).", campusName: campus.name)
    }

    /// Any password works, as in student sign-in. A known email signs in; a new one confirms first.
    func signUp(inviteCode: String, email: String, password: String) async throws -> SignInResult {
        _ = try openInvite(inviteCode)
        guard !Self.isSchoolEmail(email) else { throw CommunityError.useStudentSignUp }
        if let userID = emails[email] {
            currentUserID = userID
            return .signedIn(profiles[userID])
        }
        unconfirmedEmail = email
        return .needsEmailVerification
    }

    func completeCommunityProfile(inviteCode: String, firstName: String, lastInitial: String) async throws -> Profile {
        guard let currentUserID else { throw DummyBackendError.notSignedIn }
        let invite = try openInvite(inviteCode)
        let profile = Profile(
            id: currentUserID, campusID: invite.campusID, role: .community, firstName: firstName,
            lastInitial: lastInitial, classYear: nil, verification: .pending
        )
        profiles[currentUserID] = profile
        invites[inviteCode]?.redeemedBy = currentUserID
        return profile
    }

    /// Nobody moderates dummy data, so a new member stays pending.
    func refreshApprovalStatus() async throws -> Profile {
        try requireCurrentUser()
    }

    func createInvite() async throws -> Invite {
        let student = try requireCurrentUser()
        guard student.role == .student else { throw CommunityError.studentsOnly }
        let now = Date.now
        var quota = currentQuota(of: student.id, now: now)
        guard quota.count < Invite.monthlyLimit else { throw CommunityError.noInvitesLeft }
        quota.count += 1
        inviteQuotas[student.id] = quota
        let code = Invite.makeCode()
        invites[code] = DummyInvite(code: code, inviterID: student.id, campusID: student.campusID, createdAt: now)
        return Invite(code: code, createdAt: now, status: .waiting, shareURL: Self.shareURL(for: code))
    }

    func myInvites() async throws -> InviteList {
        let student = try requireCurrentUser()
        let now = Date.now
        let mine = invites.values.filter { $0.inviterID == student.id }.sorted { $0.createdAt > $1.createdAt }
        return InviteList(
            invites: mine.map { invite in
                let status = Invite.status(
                    createdAt: invite.createdAt, now: now, invitee: invite.redeemedBy.flatMap { profiles[$0] }, redeemed: invite.redeemedBy != nil
                )
                return Invite(code: invite.code, createdAt: invite.createdAt, status: status, shareURL: Self.shareURL(for: invite.code))
            },
            remainingThisMonth: Invite.monthlyLimit - currentQuota(of: student.id, now: now).count
        )
    }

    func revokeInvite(code: String) async throws {
        let student = try requireCurrentUser()
        guard let invite = invites[code], invite.inviterID == student.id, invite.redeemedBy == nil else { throw DummyBackendError.notFound }
        invites[code] = nil
    }

    private func openInvite(_ code: String) throws -> DummyInvite {
        guard let invite = invites[code] else { throw CommunityError.inviteNotFound }
        guard invite.redeemedBy == nil else { throw CommunityError.inviteUsed }
        guard Date.now < invite.expiresAt else { throw CommunityError.inviteExpired }
        return invite
    }

    /// This UTC month's count, as the rules keep it.
    private func currentQuota(of studentID: UUID, now: Date) -> DummyInviteQuota {
        let month = Calendar.utc.dateComponents([.year, .month], from: now)
        let year = month.year ?? 0, number = month.month ?? 0
        guard let quota = inviteQuotas[studentID], quota.year == year, quota.month == number else {
            return DummyInviteQuota(year: year, month: number, count: 0)
        }
        return quota
    }

    /// Dummy data has no website, so the link opens the app itself.
    private static func shareURL(for code: String) -> URL {
        guard let url = URL(string: "\(DeepLinkRouter.scheme)://invite/\(code)") else { preconditionFailure("An invite code is letters and digits") }
        return url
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
