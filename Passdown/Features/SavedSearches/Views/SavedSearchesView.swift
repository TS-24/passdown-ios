import SwiftUI
import UIKit

/// My saved searches with their new matches, and a way back to notification settings when alerts are off.
struct SavedSearchesView: View {
    @StateObject private var viewModel: SavedSearchesViewModel
    private let services: AppServices
    @State private var rerunRoute: SearchRoute?

    init(viewModel: @autoclosure @escaping () -> SavedSearchesViewModel, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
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
            if viewModel.showsAlertsOffBanner {
                AlertsOffBanner()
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
                StateView(kind: .empty, title: "No saved searches yet", message: "Save a search to keep watching move-out listings without repeating it.", systemImage: "bell", actionTitle: "Start a search") {
                    rerunRoute = SearchRoute()
                }
            default:
                ForEach(viewModel.searches) { search in
                    Button {
                        Task { rerunRoute = SearchRoute(query: await viewModel.rerun(search)) }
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
        .navigationDestination(item: $rerunRoute) { route in
            SearchFlowView(route: route, services: services)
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
                Text(verbatim: search.query.prefix(1).uppercased() + search.query.dropFirst())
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

/// "Alerts are off" with a shortcut to this app's notification settings.
private struct AlertsOffBanner: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            NoticeCard(kind: .warning, title: "Alerts are off", message: "You turned off notifications. Matches still show up here.")
            Button {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            } label: {
                Text("Open Settings")
            }
            .buttonStyle(.secondary)
        }
    }
}

@MainActor
private func previewSaved(_ status: NotificationAuthorization) -> some View {
    NavigationStack {
        SavedSearchesView(
            viewModel: SavedSearchesViewModel(savedSearchService: DummyBackend(), notificationService: MockNotificationService(status: status)),
            services: AppServices.dummy()
        )
    }
}

#Preview("Alerts off, Light") { previewSaved(.denied) }
#Preview("Dark") { previewSaved(.allowed).preferredColorScheme(.dark) }
#Preview("XXXL") { previewSaved(.denied).dynamicTypeSize(.accessibility5) }
