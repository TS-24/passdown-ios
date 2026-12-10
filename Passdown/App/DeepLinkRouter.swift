import Foundation
import Observation

/// Where a `passdown://` link can take you.
enum Route: Hashable, Sendable {
    case offerBoard(listingID: UUID)
    case offerDetail(offerID: UUID)
    case chat(chatID: UUID)
    case listing(listingID: UUID)
    case savedSearch(id: UUID)
}

extension Route {
    /// The tab that shows this route.
    var tab: AppTab {
        switch self {
        case .listing: .discover
        case .offerBoard, .offerDetail, .chat, .savedSearch: .profile
        }
    }
}

/// Turns a `passdown://` URL into a `Route`.
enum DeepLinkRouter {
    static let scheme = "passdown"

    /// `passdown://invite/<code>`, from a student's invite.
    static func inviteCode(from url: URL) -> String? {
        guard url.scheme == scheme, url.host() == "invite", url.pathComponents.count == 2 else { return nil }
        let code = Invite.normalizedCode(url.pathComponents[1])
        return Invite.isWellFormed(code) ? code : nil
    }

    /// `passdown://<kind>/<id>`, where kind is offer-board, offer, chat, listing, or saved-search.
    static func route(from url: URL) -> Route? {
        guard url.scheme == scheme, let kind = url.host(), url.pathComponents.count == 2,
              let id = UUID(uuidString: url.pathComponents[1]) else { return nil }
        switch kind {
        case "offer-board": return .offerBoard(listingID: id)
        case "offer": return .offerDetail(offerID: id)
        case "chat": return .chat(chatID: id)
        case "listing": return .listing(listingID: id)
        case "saved-search": return .savedSearch(id: id)
        default: return nil
        }
    }
}

/// The route waiting to be shown. Shared app-wide, so it lives in the environment.
@MainActor
@Observable
final class NavigationRouter {
    private(set) var pendingRoute: Route?
    /// An invite link opened while signed out, for sign-up to start with.
    private(set) var pendingInviteCode: String?

    func open(_ route: Route) {
        pendingRoute = route
    }

    func openInvite(code: String) {
        pendingInviteCode = code
    }

    func consumeInviteCode() -> String? {
        defer { pendingInviteCode = nil }
        return pendingInviteCode
    }

    /// The tab that shows a route clears it once pushed.
    func consume() -> Route? {
        defer { pendingRoute = nil }
        return pendingRoute
    }
}
