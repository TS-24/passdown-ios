import Foundation
import Observation

/// Where a notification or link can take you.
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
        case .offerBoard, .offerDetail, .chat: .activity
        case .savedSearch: .profile
        }
    }
}

/// Turns a push payload's `link` or a `passdown://` URL into a `Route`.
enum DeepLinkRouter {
    static let scheme = "passdown"
    static let payloadKey = "link"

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

    static func route(fromNotification userInfo: [AnyHashable: Any]) -> Route? {
        guard let link = userInfo[payloadKey] as? String, let url = URL(string: link) else { return nil }
        return route(from: url)
    }
}

/// The route waiting to be shown. Shared app-wide, so it lives in the environment.
@MainActor
@Observable
final class NavigationRouter {
    private(set) var pendingRoute: Route?

    func open(_ route: Route) {
        pendingRoute = route
    }

    /// The tab that shows a route clears it once pushed.
    func consume() -> Route? {
        defer { pendingRoute = nil }
        return pendingRoute
    }
}
