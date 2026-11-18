import Foundation
import Supabase

enum SupabaseClientProvider {
    /// One client for the app's lifetime: it owns the Keychain-stored session and token refresh,
    /// so every service must share it rather than build its own.
    static let shared: SupabaseClient = {
        let config: AppConfig
        do {
            config = try AppConfig.load()
        } catch {
            preconditionFailure("\(error)")
        }
        return SupabaseClient(
            supabaseURL: config.supabaseURL,
            supabaseKey: config.supabaseAnonKey,
            options: SupabaseClientOptions(auth: .init(emitLocalSessionAsInitialSession: true))
        )
    }()
}

extension SupabaseClient {
    func fetchProfile(userID: UUID) async throws -> Profile? {
        let profiles: [Profile] = try await from("profiles")
            .select()
            .eq("id", value: userID)
            .limit(1)
            .execute()
            .value
        return profiles.first
    }
}
