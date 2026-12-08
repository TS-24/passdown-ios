import SwiftUI

/// Opens the full-screen listing editor, which the tab shell owns. Any screen showing my listing can call it.
struct ListingEditorAction: Sendable {
    let open: @MainActor @Sendable (Listing) -> Void

    @MainActor
    func callAsFunction(_ listing: Listing) {
        open(listing)
    }
}

extension EnvironmentValues {
    @Entry var editListing = ListingEditorAction { _ in }
}
