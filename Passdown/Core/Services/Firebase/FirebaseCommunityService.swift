import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Invites, joining as a community member, and who can see a listing. Moderators approve members
/// in the Firebase console; the README says how.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseCommunityService: CommunityServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let profiles: FirebaseProfileService
    let authService: FirebaseAuthService

    /// Asks the server, since a cached copy could still show a used invite as open.
    func invitePreview(code: String) async throws -> InvitePreview {
        let invite = try await openInvite(code)
        guard let inviterName = invite.get("inviter_name") as? String, let campusID = invite.get("campus_id") as? String else {
            throw FirebaseServiceError.malformedDocument
        }
        return InvitePreview(code: code, inviterName: inviterName, campusName: try await campuses.name(ofCampus: campusID))
    }

    func signUp(inviteCode: String, email: String, password: String) async throws -> SignInResult {
        guard try await campuses.campusID(forEmail: email) == nil else { throw CommunityError.useStudentSignUp }
        _ = try await openInvite(inviteCode)
        return try await authService.signUpInvitedMember(email: email, password: password)
    }

    /// The rules take the campus and inviter from the invite, and redeem it in the same batch.
    func completeCommunityProfile(inviteCode: String, firstName: String, lastInitial: String) async throws -> Profile {
        let uid = try signedInUID()
        let invite = try await openInvite(inviteCode)
        guard let campusID = invite.get("campus_id") as? String, let inviterUID = invite.get("inviter_id") as? String else {
            throw FirebaseServiceError.malformedDocument
        }
        let batch = firestore.batch()
        batch.setData([
            "campus_id": campusID,
            "role": Profile.Role.community.rawValue,
            "verification": Profile.Verification.pending.rawValue,
            "first_name": firstName,
            "last_initial": lastInitial,
            "invite_code": inviteCode,
            "invited_by": inviterUID,
            "created_at": FieldValue.serverTimestamp(),
        ], forDocument: firestore.document("profiles/\(uid)"))
        batch.updateData(["redeemed_by": uid, "redeemed_at": FieldValue.serverTimestamp()], forDocument: invite.reference)
        try await batch.commit()
        return try await refreshApprovalStatus()
    }

    func refreshApprovalStatus() async throws -> Profile {
        guard let profile = try await profiles.profile(uid: signedInUID()) else { throw FirebaseServiceError.missingProfile }
        return profile
    }

    /// The invite and this month's count go in one batch, which the rules require of every invite.
    func createInvite() async throws -> Invite {
        let uid = try signedInUID()
        guard let student = try await profiles.profile(uid: uid), student.role == .student else { throw CommunityError.studentsOnly }
        let quotaDocument = firestore.document("invite_quotas/\(uid)")
        let now = Date.now
        let used = try await usedThisMonth(quotaDocument, now: now)
        guard used < Invite.monthlyLimit else { throw CommunityError.noInvitesLeft }
        let month = Calendar.utc.dateComponents([.year, .month], from: now)
        let campusID = try await campuses.campusID()
        let code = Invite.makeCode()
        let batch = firestore.batch()
        batch.setData([
            "inviter_id": uid,
            "inviter_name": "\(student.firstName) \(student.lastInitial).",
            "campus_id": campusID,
            "created_at": FieldValue.serverTimestamp(),
        ], forDocument: firestore.document("invites/\(code)"))
        batch.setData(["year": month.year ?? 0, "month": month.month ?? 0, "count": used + 1, "last_invite_code": code], forDocument: quotaDocument)
        try await batch.commit()
        return Invite(code: code, createdAt: now, status: .waiting, shareURL: shareURL(for: code))
    }

    /// One at a time: two invites a month keeps the list short.
    func myInvites() async throws -> InviteList {
        let uid = try signedInUID()
        let now = Date.now
        let used = try await usedThisMonth(firestore.document("invite_quotas/\(uid)"), now: now)
        var invites: [Invite] = []
        for document in try await firestore.collection("invites").whereField("inviter_id", isEqualTo: uid).getDocuments().documents {
            if let invite = try await invite(from: document, now: now) { invites.append(invite) }
        }
        return InviteList(invites: invites.sorted { $0.createdAt > $1.createdAt }, remainingThisMonth: Invite.monthlyLimit - used)
    }

    func revokeInvite(code: String) async throws {
        try await firestore.document("invites/\(code)").delete()
    }

    /// Switching back to Campus Only closes community members' pending offers in the same batch, so
    /// nobody holds an offer on a listing they can no longer see.
    func setVisibility(_ visibility: ListingVisibility, listingID: UUID) async throws -> Listing {
        let uid = try signedInUID()
        let listingDocument = firestore.document("listings/\(listingID.uuidString)")
        let batch = firestore.batch()
        batch.updateData(["visibility": visibility.rawValue], forDocument: listingDocument)
        if visibility == .campusOnly {
            let pendingOffers = try await firestore.collection("offers")
                .whereField("seller_id", isEqualTo: uid)
                .whereField("listing_id", isEqualTo: listingID.uuidString)
                .whereField("status", isEqualTo: OfferStatus.pending.rawValue)
                .getDocuments()
                .documents
            for offer in pendingOffers {
                guard let bidderUID = offer.get("bidder_id") as? String,
                      try await profiles.profile(uid: bidderUID)?.role == .community else { continue }
                batch.updateData(["status": OfferStatus.closed.rawValue], forDocument: offer.reference)
            }
        }
        try await batch.commit()
        return try await FirebaseListingService.listing(from: listingDocument.getDocument())
    }

    private func openInvite(_ code: String) async throws -> DocumentSnapshot {
        guard Invite.isWellFormed(code) else { throw CommunityError.inviteNotFound }
        let invite = try await firestore.document("invites/\(code)").getDocument(source: .server)
        guard invite.exists, let createdAt = (invite.get("created_at") as? Timestamp)?.dateValue() else { throw CommunityError.inviteNotFound }
        guard invite.get("redeemed_by") == nil else { throw CommunityError.inviteUsed }
        guard Date.now < createdAt + Invite.lifetime else { throw CommunityError.inviteExpired }
        return invite
    }

    /// The count only applies in the UTC month it was written, matching the rules.
    private func usedThisMonth(_ quotaDocument: DocumentReference, now: Date) async throws -> Int {
        let quota = try await quotaDocument.getDocument(source: .server)
        let month = Calendar.utc.dateComponents([.year, .month], from: now)
        guard quota.get("year") as? Int == month.year, quota.get("month") as? Int == month.month else { return 0 }
        return quota.get("count") as? Int ?? 0
    }

    /// A redeemed invite's status comes from the profile of whoever joined with it.
    private func invite(from document: QueryDocumentSnapshot, now: Date) async throws -> Invite? {
        guard let createdAt = (document.get("created_at") as? Timestamp)?.dateValue() else { return nil }
        let inviteeUID = document.get("redeemed_by") as? String
        var invitee: Profile?
        if let inviteeUID { invitee = try await profiles.profile(uid: inviteeUID) }
        let status = Invite.status(createdAt: createdAt, now: now, invitee: invitee, redeemed: inviteeUID != nil)
        return Invite(code: document.documentID, createdAt: createdAt, status: status, shareURL: shareURL(for: document.documentID))
    }

    /// The invite page on Firebase Hosting, since most messaging apps won't make a `passdown://` link tappable.
    private func shareURL(for code: String) -> URL {
        let site = firestore.app.options.projectID.map { "https://\($0).web.app" } ?? "\(DeepLinkRouter.scheme):/"
        guard let url = URL(string: "\(site)/invite/\(code)") else { preconditionFailure("An invite code is letters and digits") }
        return url
    }

    private func signedInUID() throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        return uid
    }
}
