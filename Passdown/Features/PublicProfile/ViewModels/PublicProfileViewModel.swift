import Combine
import Foundation
import OSLog

@MainActor
final class PublicProfileViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading, loaded(PublicProfile), failed
    }

    @Published private(set) var state: LoadState = .loading

    let user: UserSummary
    private let service: PublicProfileServiceProtocol

    init(user: UserSummary, service: PublicProfileServiceProtocol) {
        self.user = user
        self.service = service
    }

    func load() async {
        do {
            state = .loaded(try await service.publicProfile(userID: user.id))
        } catch {
            Logger.network.error("Loading a profile failed: \(error.localizedDescription, privacy: .private)")
            state = .failed
        }
    }
}
