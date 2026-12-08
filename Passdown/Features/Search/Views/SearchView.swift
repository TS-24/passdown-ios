import SwiftUI

/// Where a search starts: an empty query shows the composer, a query from Discover goes straight to results.
struct SearchRoute: Hashable {
    var query = ""
}

struct SearchFlowView: View {
    @StateObject private var viewModel: SearchViewModel
    private let startsWithResults: Bool
    @State private var isShowingResults = false

    init(route: SearchRoute, services: AppServices) {
        _viewModel = StateObject(wrappedValue: SearchViewModel(query: route.query, searchService: services.search, savedSearchService: services.savedSearches))
        startsWithResults = !route.query.isEmpty
    }

    var body: some View {
        if startsWithResults {
            SearchResultsView(viewModel: viewModel)
        } else {
            SearchComposer(viewModel: viewModel) { isShowingResults = true }
                .navigationDestination(isPresented: $isShowingResults) {
                    SearchResultsView(viewModel: viewModel)
                }
        }
    }
}

/// Describe what you need in plain words, or start from a suggestion.
private struct SearchComposer: View {
    @ObservedObject var viewModel: SearchViewModel
    let onSubmit: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                HStack(alignment: .top, spacing: Spacing.xs) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Color.brand)
                        .padding(.top, Spacing.xs)
                        .accessibilityHidden(true)
                    TextField(text: $viewModel.query, prompt: Text("cheap mini fridge I can pick up near North Campus this week"), axis: .vertical) {
                        Text("Describe what you need")
                    }
                    .font(.passdownBody)
                    .lineLimit(2...5)
                    .focused($isFocused)
                    .submitLabel(.search)
                    .onSubmit(submit)
                    .accessibilityLabel(Text("Describe what you need"))
                }
                .padding(Spacing.md)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.lg))
                .overlay { RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Color.brand, lineWidth: Size.hairline) }
                Text("Try describing")
                    .font(.passdownHeadline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(SearchViewModel.suggestions, id: \.self) { suggestion in
                    Button {
                        viewModel.query = suggestion
                        submit()
                    } label: {
                        Text(verbatim: "“\(suggestion)”")
                            .font(.passdownBody)
                            .foregroundStyle(Color.ink)
                            .frame(maxWidth: .infinity, minHeight: Size.minTapTarget, alignment: .leading)
                            .padding(.horizontal, Spacing.md)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
                    }
                    .buttonStyle(.plain)
                }
                NoticeCard(kind: .info, message: "Your searches stay private. Suggestions never show what someone else searched for.")
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Search"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button(action: submit) { Text("Search") }
                .buttonStyle(.primary)
                .disabled(viewModel.trimmedQuery.isEmpty)
                .padding(Spacing.md)
                .background(.bar)
        }
        .defaultFocus($isFocused, true)
    }

    private func submit() {
        guard !viewModel.trimmedQuery.isEmpty else { return }
        onSubmit()
    }
}

#Preview("Light") { NavigationStack { SearchFlowView(route: SearchRoute(), services: AppServices.dummy()) } }
#Preview("Dark") { NavigationStack { SearchFlowView(route: SearchRoute(), services: AppServices.dummy()) }.preferredColorScheme(.dark) }
#Preview("XXXL") { NavigationStack { SearchFlowView(route: SearchRoute(), services: AppServices.dummy()) }.dynamicTypeSize(.accessibility5) }
