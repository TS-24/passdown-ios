import Foundation

enum AppTab: Hashable, CaseIterable, Identifiable {
    case discover, activity, create, myListings, profile

    var id: Self { self }

    /// Community members can't list, so they get no Create or My listings.
    static func tabs(for role: Profile.Role) -> [AppTab] {
        switch role {
        case .student: allCases
        case .community: [.discover, .activity, .profile]
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .discover: "Discover"
        case .activity: "Activity"
        case .create: "Create"
        case .myListings: "My listings"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .discover: "house"
        case .activity: "arrow.triangle.2.circlepath"
        case .create: "plus"
        case .myListings: "list.bullet"
        case .profile: "person.crop.circle"
        }
    }
}
