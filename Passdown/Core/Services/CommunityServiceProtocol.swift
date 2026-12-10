import Foundation

enum CommunityError: LocalizedError, Equatable {
    case inviteNotFound, inviteUsed, inviteExpired, finishJoining, useStudentSignUp, noInvitesLeft, studentsOnly, notApproved
    case auth(AuthError)

    var errorDescription: String? {
        switch self {
        case .inviteNotFound: String(localized: "That invite code isn't right. Check the link, or ask the student who sent it.")
        case .inviteUsed: String(localized: "Someone already joined with this invite. Ask the student for a new one.")
        case .inviteExpired: String(localized: "This invite expired. Ask the student for a new one.")
        case .finishJoining: String(localized: "Enter your invite code to finish joining.")
        case .useStudentSignUp: String(localized: "That's a school email. Go back and choose I'm a student.")
        case .noInvitesLeft: String(localized: "You've used both invites this month. You get two more on the 1st.")
        case .studentsOnly: String(localized: "Only verified students can do that.")
        case .notApproved: String(localized: "A Passdown moderator hasn't approved your account yet.")
        case .auth(let error): error.errorDescription
        }
    }
}

protocol CommunityServiceProtocol: Sendable {
    /// Checks an invite before the invitee has an account.
    func invitePreview(code: String) async throws -> InvitePreview
    /// Creates the account for an invited email, or signs in to it, and emails a verification link
    /// until it's confirmed. School emails sign up as students instead.
    func signUp(inviteCode: String, email: String, password: String) async throws -> SignInResult
    /// Creates the profile and redeems the invite together. The member waits for a moderator.
    func completeCommunityProfile(inviteCode: String, firstName: String, lastInitial: String) async throws -> Profile
    /// Re-reads the profile, for "Check status" while a moderator hasn't decided.
    func refreshApprovalStatus() async throws -> Profile
    func createInvite() async throws -> Invite
    func myInvites() async throws -> InviteList
    func revokeInvite(code: String) async throws
    func setVisibility(_ visibility: ListingVisibility, listingID: UUID) async throws -> Listing
}
