import SwiftUI

/// My saved searches with their new matches.
struct SavedSearchesView: View {
    @StateObject private var viewModel: SavedSearchesViewModel
    private let viewerID: UUID
    private let services: AppServices
    @State private var rerunSearch: SavedSearch?

    init(viewModel: @autoclosure @escaping () -> SavedSearchesViewModel, viewerID: UUID, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.viewerID = viewerID
        self.services = services
    }

    var body: some View {
        List {
            if let failure = viewModel.actionFailure {
                NoticeCard(
                    kind: .warning,
                    message: failure == .notBuiltYet
                        ? "Deleting saved searches isn't built yet, so that search is still here."
                        : "Couldn't delete that search. Check your connection and try again."
                )
                .listRowSeparator(.hidden)
            }
            switch viewModel.loadState {
            case .loading where viewModel.searches.isEmpty:
                ProgressView().frame(maxWidth: .infinity)
            case .failed(.notBuiltYet) where viewModel.searches.isEmpty:
                StateView(
                    kind: .empty, title: "Saved searches aren't built yet",
                    message: "Saving and watching searches hasn't been connected to the server yet.",
                    systemImage: "hammer"
                )
            case .failed where viewModel.searches.isEmpty:
                StateView(kind: .error, title: "Couldn't load saved searches", message: "Check your connection and try again.", actionTitle: "Retry") {
                    Task { await viewModel.load() }
                }
            case _ where viewModel.searches.isEmpty:
                StateView(
                    kind: .empty, title: "No saved searches yet",
                    message: "Search or filter in Discover, then tap Save search to keep watching for new listings.", systemImage: "bookmark"
                )
            default:
                ForEach(viewModel.searches) { search in
                    Button {
                        rerunSearch = search
                        Task { await viewModel.rerun(search) }
                    } label: {
                        SavedSearchRow(search: search)
                    }
                }
                .onDelete { offsets in
                    let removed = offsets.map { viewModel.searches[$0] }
                    Task { for search in removed { await viewModel.delete(search) } }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.canvas)
        .navigationTitle(Text("Saved searches"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $rerunSearch) { search in
            SavedSearchResultsView(search: search, viewerID: viewerID, services: services)
        }
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
    }
}

private struct SavedSearchRow: View {
    let search: SavedSearch

    var body: some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: search.summary)
                    .font(.passdownHeadline)
                    .foregroundStyle(Color.ink)
                if search.newMatchCount > 0 {
                    TagBadge(Text("^[\(search.newMatchCount) new match](inflect: true)"), tone: .option(.bid))
                } else {
                    Text("No new matches").font(.passdownFootnote).foregroundStyle(Color.muted)
                }
            }
            Spacer(minLength: Spacing.xs)
            Image(systemName: "chevron.right").foregroundStyle(Color.muted).accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private func previewSaved() -> some View {
    NavigationStack {
        SavedSearchesView(viewModel: SavedSearchesViewModel(savedSearchService: DummyBackend()), viewerID: PreviewData.jordan.id, services: AppServices.dummy())
    }
}

#Preview("Light") { previewSaved() }
#Preview("Dark") { previewSaved().preferredColorScheme(.dark) }
#Preview("XXXL") { previewSaved().dynamicTypeSize(.accessibility5) }
