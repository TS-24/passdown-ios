import Foundation

/// Reads sign-in codes from the local Supabase mail server (Mailpit on port 54324).
enum MailpitClient {
    private static let baseURL = URL(string: "http://127.0.0.1:54324/api/v1")!

    private struct SearchResponse: Decodable {
        struct Message: Decodable {
            let ID: String
        }

        let messages: [Message]
    }

    private struct MessageResponse: Decodable {
        let Text: String
    }

    enum MailpitError: Error {
        case noCode(String)
    }

    /// Polls until an email to `address` arrives and returns the 6-digit code in it.
    static func latestCode(for address: String, timeout: TimeInterval = 15) async throws -> String {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if let code = try await fetchLatestCode(for: address) {
                return code
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        throw MailpitError.noCode(address)
    }

    private static func fetchLatestCode(for address: String) async throws -> String? {
        var components = URLComponents(url: baseURL.appending(path: "search"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "query", value: "to:\(address)")]
        let (searchData, _) = try await URLSession.shared.data(from: components.url!)
        guard let latest = try JSONDecoder().decode(SearchResponse.self, from: searchData).messages.first else {
            return nil
        }
        let (messageData, _) = try await URLSession.shared.data(from: baseURL.appending(path: "message/\(latest.ID)"))
        let text = try JSONDecoder().decode(MessageResponse.self, from: messageData).Text
        return text.firstMatch(of: /\b(\d{6})\b/).map { String($0.1) }
    }
}
