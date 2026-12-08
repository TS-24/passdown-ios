import Foundation

enum AppTab: Hashable, CaseIterable, Identifiable {
    case discover, add, profile

    var id: Self { self }

    /// Community members can't list, so they get no Add tab. My listings and Activity live inside Profile.
    static func tabs(for role: Profile.Role) -> [AppTab] {
        switch role {
        case .student: allCases
        case .community: [.discover, .profile]
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .discover: "Discover"
        case .add: "Add"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .discover: "house"
        case .add: "plus"
        case .profile: "person.crop.circle"
        }
    }
}
