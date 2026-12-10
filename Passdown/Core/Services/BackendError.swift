import Foundation

/// Live mode's answer for AI search, which needs a server to hold its model key. Dummy mode has it.
enum BackendError: LocalizedError {
    case notBuiltYet

    var errorDescription: String? {
        String(localized: "This part of Passdown isn't connected yet. Turn on dummy data to try it.")
    }
}
