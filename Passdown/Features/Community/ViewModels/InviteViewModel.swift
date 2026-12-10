import Combine
import Foundation
import OSLog

/// A student's invites for people off campus: two a month, each a link that works for 14 days.
@MainActor
final class InviteViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading, loaded, failed
    }

    @Published private(set) var loadState: LoadState = .loading
    @Published private(set) var invites: [Invite] = []
    @Published private(set) var remainingThisMonth = 0
    /// The invite just created, shown with its share link.
    @Published private(set) var newInvite: Invite?
    @Published private(set) var isCreating = false
    @Published var failure: CommunityError?

    private let communityService: CommunityServiceProtocol

    init(communityService: CommunityServiceProtocol) {
        self.communityService = communityService
    }

    var canCreate: Bool {
        loadState == .loaded && remainingThisMonth > 0 && !isCreating
    }

    func load() async {
        do {
            let list = try await communityService.myInvites()
            invites = list.invites
            remainingThisMonth = list.remainingThisMonth
            loadState = .loaded
        } catch {
            Logger.network.error("Loading invites failed: \(error.localizedDescription, privacy: .private)")
            loadState = .failed
        }
    }

    func createInvite() async {
        guard canCreate else { return }
        isCreating = true
        defer { isCreating = false }
        do {
            let invite = try await communityService.createInvite()
            newInvite = invite
            invites.insert(invite, at: 0)
            remainingThisMonth -= 1
        } catch {
            report(error, doing: "Creating an invite")
        }
    }

    func revoke(_ invite: Invite) async {
        do {
            try await communityService.revokeInvite(code: invite.code)
            invites.removeAll { $0.code == invite.code }
            if newInvite?.code == invite.code { newInvite = nil }
        } catch {
            report(error, doing: "Revoking an invite")
        }
    }

    private func report(_ error: Error, doing action: String) {
        Logger.network.error("\(action, privacy: .public) failed: \(error.localizedDescription, privacy: .private)")
        failure = error as? CommunityError ?? .auth(AuthError(error))
    }
}
