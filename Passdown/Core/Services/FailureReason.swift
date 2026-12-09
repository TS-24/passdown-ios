import Foundation

/// Why something failed, so a screen can say a feature isn't built yet instead of blaming the connection.
enum FailureReason: Equatable, Sendable {
    /// Live mode reached a placeholder service whose Firebase version doesn't exist yet.
    case notBuiltYet
    case other

    init(_ error: Error) {
        if case .notBuiltYet? = error as? BackendError {
            self = .notBuiltYet
        } else {
            self = .other
        }
    }
}
