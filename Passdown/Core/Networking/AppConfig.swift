import Foundation

/// Backend settings injected at build time from Config/*.xcconfig through Info.plist.
struct AppConfig: Sendable {
    let supabaseURL: URL
    let supabaseAnonKey: String

    enum LoadError: Error, CustomStringConvertible {
        case missing(key: String)

        var description: String {
            switch self {
            case .missing(let key):
                "\(key) is missing from Info.plist. Copy Config/Example.xcconfig to Config/Debug.xcconfig and fill it in."
            }
        }
    }

    static func load(from bundle: Bundle = .main) throws -> AppConfig {
        guard let urlString = bundle.object(forInfoDictionaryKey: "SupabaseURL") as? String,
              let url = URL(string: urlString), url.host() != nil else {
            throw LoadError.missing(key: "SupabaseURL")
        }
        guard let anonKey = bundle.object(forInfoDictionaryKey: "SupabaseAnonKey") as? String,
              !anonKey.isEmpty, !anonKey.hasPrefix("replace-") else {
            throw LoadError.missing(key: "SupabaseAnonKey")
        }
        return AppConfig(supabaseURL: url, supabaseAnonKey: anonKey)
    }
}
