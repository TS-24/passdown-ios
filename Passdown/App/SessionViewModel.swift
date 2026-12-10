import Foundation
import Observation
import OSLog

enum SessionState: Equatable {
    case loading, signedOut, needsProfile, restoreFailed
    case signedIn(Profile)
    /// A community member a moderator hasn't approved, or turned down.
    case awaitingApproval(Profile)
}

/// Who is signed in. Shared by every feature, so it lives in the environment.
@MainActor
@Observable
final class SessionViewModel {
    private(set) var state: SessionState = .loading

    private let authService: AuthServiceProtocol
    private let profileService: ProfileServiceProtocol

    init(authService: AuthServiceProtocol, profileService: ProfileServiceProtocol) {
        self.authService = authService
        self.profileService = profileService
    }

    var profile: Profile? {
        guard case .signedIn(let profile) = state else { return nil }
        return profile
    }

    func restore() async {
        state = .loading
        guard await authService.currentSession() != nil else {
            state = .signedOut
            return
        }
        do {
            if let profile = try await profileService.currentProfile() {
                state = Self.state(for: profile)
            } else {
                state = .needsProfile
            }
        } catch {
            Logger.auth.error("Restoring the profile failed: \(error.localizedDescription, privacy: .private)")
            state = .restoreFailed
        }
    }

    func didSignIn(_ profile: Profile) {
        state = Self.state(for: profile)
    }

    var role: Profile.Role? {
        profile?.role
    }

    /// Community members reach the app only once a moderator approves them.
    private static func state(for profile: Profile) -> SessionState {
        guard profile.role == .community, profile.verification != .community else { return .signedIn(profile) }
        return .awaitingApproval(profile)
    }

    func signOut() async {
        do {
            try await authService.signOut()
        } catch {
            Logger.auth.error("Sign out failed: \(error.localizedDescription, privacy: .private)")
        }
        state = .signedOut
    }
}
