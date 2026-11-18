import SwiftUI

/// Publish (or save) success, shown in place of the create flow.
struct PublishedView: View {
    let listing: Listing
    let isEdit: Bool
    let onDone: () -> Void

    var body: some View {
        ResultScreen(tone: .success, systemImage: "checkmark", title: title, message: message) {
            Button("Done", action: onDone)
                .buttonStyle(.primary)
        }
        .navigationBarBackButtonHidden()
    }

    private var title: Text {
        isEdit ? Text("Changes saved") : Text("Ready for a new home")
    }

    private var message: Text {
        isEdit
            ? Text("Your \(listing.title) is updated.")
            : Text("Your \(listing.title) is live in Discover. Manage it from Profile, under My listings.")
    }
}

#Preview("Published, Light") { PublishedView(listing: PreviewData.fridge, isEdit: false) {} }
#Preview("Published, Dark") { PublishedView(listing: PreviewData.fridge, isEdit: false) {}.preferredColorScheme(.dark) }
#Preview("Edited, XXXL") { PublishedView(listing: PreviewData.bins, isEdit: true) {}.dynamicTypeSize(.accessibility5) }
