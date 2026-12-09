import SwiftUI

/// Ranked results with a one-line reason each, and chips that narrow them on device.
struct SearchResultsView: View {
    @ObservedObject var viewModel: SearchViewModel

    var body: some View {
        VStack(spacing: 0) {
            QueryRecap(query: viewModel.trimmedQuery)
            ResultChips(viewModel: viewModel)
            ResultsContent(viewModel: viewModel)
                .frame(maxHeight: .infinity)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Search results"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard viewModel.state == .idle else { return }
            await viewModel.search()
        }
    }
}

private struct QueryRecap: View {
    let query: String

    var body: some View {
        Label { Text(verbatim: query).lineLimit(2) } icon: { Image(systemName: "sparkles").foregroundStyle(Color.brand) }
            .font(.passdownSubheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.sm)
            .background(Color.brandSoft)
    }
}

private struct ResultChips: View {
    @ObservedObject var viewModel: SearchViewModel

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
                chip(Text("Best match"), isSelected: viewModel.activeChips.isEmpty) { viewModel.clearChips() }
                ForEach(SearchViewModel.Chip.allCases, id: \.self) { chip in
                    self.chip(chip.title, isSelected: viewModel.activeChips.contains(chip)) { viewModel.toggle(chip) }
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: Text, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.passdownSubheadlineEmphasized)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: Size.minTapTarget)
                .foregroundStyle(isSelected ? Color.onBrand : Color.ink)
                .background(isSelected ? Color.brand : Color.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(isSelected ? Color.clear : Color.line, lineWidth: Size.hairline) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ResultsContent: View {
    @ObservedObject var viewModel: SearchViewModel

    var body: some View {
        switch viewModel.state {
        case .idle, .loading:
            VStack(spacing: Spacing.sm) {
                ProgressView()
                Text("Finding matches…").font(.passdownSubheadline).foregroundStyle(Color.muted)
            }
        case .failed(.notBuiltYet):
            // Retrying can't help until the feature exists, so there's no Retry here.
            StateView(
                kind: .empty, title: "This search isn't built yet",
                message: "Searching by description hasn't been connected to the server yet. The search bar on Discover works in the meantime.",
                systemImage: "hammer"
            )
        case .failed:
            StateView(kind: .error, title: "Search didn't work", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.search() }
            }
        case .loaded(let response):
            ResultsList(viewModel: viewModel, isKeywordFallback: response.isKeywordFallback)
        }
    }
}

private struct ResultsList: View {
    @ObservedObject var viewModel: SearchViewModel
    let isKeywordFallback: Bool

    var body: some View {
        let results = viewModel.visibleResults
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Text("^[\(results.count) match](inflect: true)")
                        .font(.passdownHeadline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { Task { await viewModel.saveSearch() } } label: {
                        Label(viewModel.isSaved ? "Saved" : "Save search", systemImage: viewModel.isSaved ? "bell.fill" : "bell")
                            .font(.passdownSubheadlineEmphasized)
                            .frame(minHeight: Size.minTapTarget)
                    }
                    .disabled(viewModel.isSaved)
                }
                if let failure = viewModel.saveFailure {
                    NoticeCard(
                        kind: .warning,
                        message: failure == .notBuiltYet
                            ? "Saving searches isn't built yet, so this search wasn't saved."
                            : "Couldn't save this search. Check your connection and try again."
                    )
                }
                if isKeywordFallback {
                    NoticeCard(kind: .info, message: "Showing keyword matches.")
                }
                if results.isEmpty {
                    StateView(kind: .empty, title: "No matches", message: "Try different words or fewer filters.", systemImage: "magnifyingglass")
                }
                ForEach(results) { result in
                    NavigationLink(value: result.listing) {
                        ResultCard(result: result)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Spacing.md)
        }
    }
}

private struct ResultCard: View {
    let result: SearchResult

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            ListingThumbnail(url: result.listing.coverPhotoURL, category: result.listing.listing.category, tint: result.listing.listing.sortedOptions.first ?? .free)
                .frame(width: Size.thumbnail, height: Size.thumbnail)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: result.listing.listing.title).font(.passdownHeadline).foregroundStyle(Color.ink)
                FlowLayout {
                    ForEach(result.listing.listing.sortedOptions, id: \.self) { option in
                        ExchangeOptionBadge(option: option, priceDollars: result.listing.listing.priceDollars)
                    }
                }
                Label {
                    Text("\(Text("Why it matched:").bold()) \(result.reason)")
                } icon: {
                    Image(systemName: "sparkles")
                }
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }
}

extension SearchViewModel.Chip {
    var title: Text {
        switch self {
        case .willTrade: Text("Will trade")
        case .under20: Text("Under \(Self.underPriceDollars.formatted(.dollars))")
        case .pickupThisWeek: Text("Pickup this week")
        case .freeOnly: Text("Free only")
        }
    }
}

@MainActor
private func previewResults() -> some View {
    NavigationStack {
        SearchFlowView(route: SearchRoute(query: "cheap mini fridge near North Campus this week"), services: AppServices.dummy())
    }
}

#Preview("Light") { previewResults() }
#Preview("Dark") { previewResults().preferredColorScheme(.dark) }
#Preview("XXXL") { previewResults().dynamicTypeSize(.accessibility5) }
