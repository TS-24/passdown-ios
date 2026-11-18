import SwiftUI

/// Changes who can see one of my listings, with copy that explains the choice as you make it.
struct VisibilityView: View {
    @StateObject private var viewModel: VisibilityViewModel
    private let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(viewModel: @autoclosure @escaping () -> VisibilityViewModel, onSaved: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onSaved = onSaved
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                ListingSummaryRow(item: viewModel.listing, subtitle: Text("Edit who can see this listing"))
                Text("Who can see it?")
                    .font(.passdownTitle2)
                    .accessibilityAddTraits(.isHeader)
                SelectableRow(title: Text("Campus Only"), subtitle: Text("Verified students on your campus"), isSelected: viewModel.selection == .campusOnly) {
                    viewModel.selection = .campusOnly
                }
                SelectableRow(title: Text("Campus + Community"), subtitle: Text("Students and verified local members"), isSelected: viewModel.selection == .campusPlusCommunity) {
                    viewModel.selection = .campusPlusCommunity
                }
                if viewModel.selection == .campusPlusCommunity {
                    NoticeCard(kind: .info, message: "Verified community members can see this listing and offer cash. Your student status stays visible.")
                    CommunityOfferPreview()
                } else {
                    NoticeCard(kind: .info, message: "Community members never see Campus Only listings. Switching back closes their pending offers.")
                }
                if viewModel.didFailToSave {
                    NoticeCard(kind: .danger, message: "Couldn't save. Check your connection and try again.")
                }
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Listing visibility"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button { Task { await viewModel.save() } } label: { Text("Save visibility") }
                .buttonStyle(.primary(isLoading: viewModel.isSaving))
                .disabled(!viewModel.hasChanges)
                .padding(Spacing.md)
                .background(.bar)
        }
        .onChange(of: viewModel.savedListing) { _, saved in
            guard saved != nil else { return }
            onSaved()
            dismiss()
        }
    }
}

/// Figma's dashed preview of what a community member could send.
private struct CommunityOfferPreview: View {
    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "person.crop.circle")
                .font(.passdownTitle2)
                .foregroundStyle(Color.trust)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                VerificationBadge(level: .community)
                Text("They could claim it or offer cash").font(.passdownSubheadlineEmphasized)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.sm)
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Color.trust, style: StrokeStyle(lineWidth: Size.hairline, dash: [Spacing.xxs])) }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private func previewVisibility(_ listing: Listing) -> some View {
    NavigationStack {
        VisibilityView(
            viewModel: VisibilityViewModel(listing: FeedListing(listing: listing, seller: UserSummary(PreviewData.jordan)), communityService: DummyBackend()),
            onSaved: {}
        )
    }
}

#Preview("Campus Only, Light") { previewVisibility(PreviewData.fridge) }
#Preview("Shared, Dark") {
    var shared = PreviewData.monitor
    shared.visibility = .campusPlusCommunity
    return previewVisibility(shared).preferredColorScheme(.dark)
}
#Preview("XXXL") { previewVisibility(PreviewData.fridge).dynamicTypeSize(.accessibility5) }
