import Foundation
import Testing
@testable import Passdown

struct DeepLinkRouterTests {
    private let id = UUID()

    @Test func parsesEachRoute() throws {
        let cases: [(String, Route)] = [
            ("passdown://offer-board/\(id.uuidString)", .offerBoard(listingID: id)),
            ("passdown://offer/\(id.uuidString)", .offerDetail(offerID: id)),
            ("passdown://chat/\(id.uuidString)", .chat(chatID: id)),
            ("passdown://listing/\(id.uuidString.lowercased())", .listing(listingID: id)),
            ("passdown://saved-search/\(id.uuidString)", .savedSearch(id: id)),
        ]
        for (link, expected) in cases {
            #expect(DeepLinkRouter.route(from: try #require(URL(string: link))) == expected)
        }
    }

    /// Offers, chats, and saved searches live inside Profile now that Activity has no tab.
    @Test func everyRouteOpensOnDiscoverOrProfile() {
        #expect(Route.listing(listingID: id).tab == .discover)
        for route: Route in [.offerBoard(listingID: id), .offerDetail(offerID: id), .chat(chatID: id), .savedSearch(id: id)] {
            #expect(route.tab == .profile)
        }
    }

    @Test func readsTheLinkFromAPushPayload() {
        let userInfo: [AnyHashable: Any] = ["aps": ["alert": "Offer accepted"], "link": "passdown://chat/\(id.uuidString)"]
        #expect(DeepLinkRouter.route(fromNotification: userInfo) == .chat(chatID: id))
    }

    @Test func ignoresAnythingElse() throws {
        for link in ["https://passdown.app/chat/\(id.uuidString)", "passdown://chat/not-an-id", "passdown://settings/\(id.uuidString)", "passdown://chat"] {
            #expect(DeepLinkRouter.route(from: try #require(URL(string: link))) == nil)
        }
        #expect(DeepLinkRouter.route(fromNotification: ["aps": ["alert": "Hi"]]) == nil)
    }
}
