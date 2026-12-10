import SwiftUI

/// The five-step create flow, also used prefilled to edit a listing.
struct CreateListingView: View {
    @StateObject private var viewModel: CreateListingViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isConfirmingClose = false

    private let onFinished: (Listing?) -> Void

    init(viewModel: @autoclosure @escaping () -> CreateListingViewModel, onFinished: @escaping (Listing?) -> Void = { _ in }) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            if let listing = viewModel.publishedListing {
                PublishedView(listing: listing, isEdit: viewModel.isEditing) { onFinished(listing) }
            } else {
                steps
                    .navigationTitle(viewModel.isEditing ? Text("Edit listing") : Text("New listing"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { closeButton }
            }
        }
        .task {
            viewModel.loadDraft()
            await viewModel.loadPhotoURLs()
            await viewModel.loadCampus()
        }
    }

    private var steps: some View {
        VStack(spacing: 0) {
            StepProgressBar(step: viewModel.step.rawValue, totalSteps: CreateListingStep.allCases.count)
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.sm)
            ScrollView {
                CreateListingStepContent(viewModel: viewModel)
                    .padding(Spacing.md)
                    .id(viewModel.step)
                    .transition(reduceMotion ? .opacity : .push(from: .trailing))
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(reduceMotion ? nil : .default, value: viewModel.step)
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom) {
            CreateListingFooter(viewModel: viewModel)
        }
    }

    private var closeButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") {
                if viewModel.needsCloseConfirmation {
                    isConfirmingClose = true
                } else {
                    // An edit closes without asking, dropping photos uploaded for it that were never saved.
                    Task { await viewModel.discard() }
                    onFinished(nil)
                }
            }
            .confirmationDialog("Keep this draft?", isPresented: $isConfirmingClose, titleVisibility: .visible) {
                Button("Save draft") {
                    viewModel.saveDraft()
                    onFinished(nil)
                }
                Button("Discard draft", role: .destructive) {
                    Task { await viewModel.discard() }
                    onFinished(nil)
                }
            } message: {
                Text("A saved draft opens where you left off next time.")
            }
        }
    }
}

private struct CreateListingStepContent: View {
    @ObservedObject var viewModel: CreateListingViewModel

    var body: some View {
        switch viewModel.step {
        case .photo: PhotoStepView(viewModel: viewModel)
        case .item: ItemStepView(viewModel: viewModel)
        case .details: DetailsStepView(viewModel: viewModel)
        case .options: OptionsStepView(viewModel: viewModel)
        case .deadlines: DeadlinesStepView(viewModel: viewModel)
        }
    }
}

private struct CreateListingFooter: View {
    @ObservedObject var viewModel: CreateListingViewModel

    var body: some View {
        VStack(spacing: Spacing.sm) {
            if let error = viewModel.error {
                PublishErrorCard(error: error)
            }
            HStack(spacing: Spacing.sm) {
                if viewModel.step.previous != nil {
                    Button("Back", action: viewModel.goBack)
                        .buttonStyle(.secondary)
                }
                if viewModel.step.next != nil {
                    Button("Continue", action: viewModel.goForward)
                        .buttonStyle(.primary)
                        .disabled(!viewModel.canContinue)
                } else {
                    Button(publishTitle) { Task { await viewModel.publish() } }
                        .buttonStyle(.primary(isLoading: viewModel.isPublishing))
                        .disabled(!viewModel.canPublish)
                }
            }
        }
        .padding(Spacing.md)
        .background(.bar)
    }

    private var publishTitle: LocalizedStringKey {
        if viewModel.error == .photoUploadFailed || viewModel.error == .publishFailed { return "Retry" }
        return viewModel.isEditing ? "Save changes" : "Publish"
    }
}

private struct PublishErrorCard: View {
    let error: CreateListingError

    var body: some View {
        switch error {
        case .photoUploadFailed:
            NoticeCard(kind: .warning, title: "Photo upload failed", message: "Check your connection and try again. The draft is saved.")
        case .publishFailed:
            NoticeCard(kind: .warning, title: "Couldn't publish", message: "Check your connection and try again. The draft is saved.")
        case .campusUnavailable:
            NoticeCard(kind: .warning, message: "Couldn't load your campus's pickup spots. Check your connection.")
        }
    }
}

@MainActor
private func previewViewModel(step: CreateListingStep = .photo) -> CreateListingViewModel {
    let viewModel = CreateListingViewModel(
        ownerID: PreviewData.jordanID,
        listingService: MockListingService(),
        campusService: MockCampusService(),
        imageProcessor: PassthroughImageProcessor(),
        draftStore: InMemoryListingDraftStore()
    )
    viewModel.draft.step = step
    return viewModel
}

#Preview("Photo, Light") { CreateListingView(viewModel: previewViewModel()) }
#Preview("Options, Dark") { CreateListingView(viewModel: previewViewModel(step: .options)).preferredColorScheme(.dark) }
#Preview("Item, XXXL") { CreateListingView(viewModel: previewViewModel(step: .item)).dynamicTypeSize(.accessibility5) }
