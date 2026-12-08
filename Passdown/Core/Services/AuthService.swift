import Foundation
import OSLog
import Supabase

struct AuthService: AuthServiceProtocol {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func sendEmailCode(to email: String) async throws {
        do {
            try await client.auth.signInWithOTP(email: email, shouldCreateUser: true)
        } catch {
            throw Self.mapped(error)
        }
    }

    func verifyEmailCode(email: String, code: String) async throws -> Profile? {
        do {
            let response = try await client.auth.verifyOTP(email: email, token: code, type: .email)
            return try await client.fetchProfile(userID: response.user.id)
        } catch {
            throw Self.mapped(error)
        }
    }

    func currentSession() async -> AuthSession? {
        guard let session = client.auth.currentSession else { return nil }
        return AuthSession(userID: session.user.id, email: session.user.email)
    }

    func signOut() async throws {
        do {
            try await client.auth.signOut(scope: .local)
        } catch {
            throw Self.mapped(error)
        }
    }

    /// The auth server answers a wrong or expired code with `otp_expired`, and the campus-email
    /// hook rejects with the message `domain_not_allowed`.
    private static func mapped(_ error: Error) -> Error {
        if error is URLError { return AuthError.network }
        guard case let Auth.AuthError.api(message, errorCode, _, _) = error else { return error }
        if message == "domain_not_allowed" { return AuthError.domainNotAllowed }
        if errorCode.rawValue == "otp_expired" { return AuthError.invalidCode }
        Logger.auth.error("Unhandled auth error \(errorCode.rawValue, privacy: .public)")
        return AuthError.unknown
    }
}
