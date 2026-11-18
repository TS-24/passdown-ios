import SwiftUI

/// Your own listings: Active (including reserved and expired ones) and Completed.
struct MyListingsView: View {
    @StateObject private var viewModel: MyListingsViewModel
    private let viewer: Profile
    private let services: AppServices
    private let refreshID: UUID
    private let onCreate: () -> Void

    init(
        viewModel: @autoclosure @escaping () -> MyListingsViewModel,
        viewer: Profile,
        services: AppServices,
        refreshID: UUID = UUID(),
        onCreate: @escaping () -> Void
    ) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.viewer = viewer
        self.services = services
        self.refreshID = refreshID
        self.onCreate = onCreate
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.sm) {
                Picker(selection: $viewModel.segment) {
                    Text("Active").tag(MyListingsViewModel.Segment.active)
                    Text("Completed").tag(MyListingsViewModel.Segment.completed)
                } label: {
                    Text("Show")
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Spacing.md)
                MyListingsContent(viewModel: viewModel, viewer: viewer, onCreate: onCreate)
                    .frame(maxHeight: .infinity)
            }
            .background(Color.canvas)
            .navigationTitle(Text(AppTab.myListings.title))
            .listingDestinations(viewer: viewer, services: services)
            .task(id: refreshID) { await viewModel.load() }
            .fullScreenCover(item: passedDownResult) { result in
                PassedDownView(result: result, exchange: viewModel.exchangeJustCompleted, services: services) {
                    viewModel.segment = .completed
                }
            }
        }
    }

    private var passedDownResult: Binding<PassedDownResult?> {
        Binding(get: { viewModel.passedDownResult }, set: { if $0 == nil { viewModel.dismissPassedDownResult() } })
    }
}

private struct MyListingsContent: View {
    @ObservedObject var viewModel: MyListingsViewModel
    let viewer: Profile
    let onCreate: () -> Void

    var body: some View {
        switch (viewModel.loadState, viewModel.segment) {
        case (.loading, _) where viewModel.listings.isEmpty:
            ProgressView()
        case (.failed, _) where viewModel.listings.isEmpty:
            StateView(kind: .error, title: "Couldn't load your listings", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case (_, .active) where viewModel.activeListings.isEmpty:
            StateView(kind: .empty, title: "Nothing listed yet", message: "Pass something down in under a minute.", systemImage: "shippingbox", actionTitle: "Create listing", action: onCreate)
        case (_, .completed) where viewModel.completedListings.isEmpty:
            StateView(kind: .empty, title: "Nothing passed down yet", message: "Items you pass down show up here.", systemImage: "checkmark.seal")
        case (_, .active):
            ActiveListingsList(viewModel: viewModel, viewer: viewer)
        case (_, .completed):
            CompletedListingsList(viewModel: viewModel)
        }
    }
}

private struct ActiveListingsList: View {
    @ObservedObject var viewModel: MyListingsViewModel
    let viewer: Profile
    @Environment(\.editListing) private var editListing

    var body: some View {
        List {
            if let error = viewModel.completionError {
                NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
            }
            ForEach(viewModel.activeListings) { listing in
                NavigationLink(value: feedListing(listing)) {
                    MyListingRow(viewModel: viewModel, listing: listing)
                }
                .swipeActions {
                    if listing.status == .active {
                        Button("Edit", systemImage: "pencil") { editListing(listing) }
                            .tint(Color.brand)
                    }
                }
                if viewModel.needsCompletion(listing) {
                    CompletionCard {
                        Task { await viewModel.markPassedDown(listing) }
                    }
                    .listRowSeparator(.hidden)
                }
            }
        }
        .refreshable { await viewModel.load() }
    }

    /// My own listing, shaped like the feed's so its detail shows the owner actions.
    private func feedListing(_ listing: Listing) -> FeedListing {
        FeedListing(listing: listing, seller: UserSummary(viewer), coverPhotoURL: viewModel.photoURL(for: listing), responseCount: viewModel.pendingCount(for: listing))
    }
}

private struct CompletedListingsList: View {
    @ObservedObject var viewModel: MyListingsViewModel

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(viewModel.completedListings.count, format: .number).font(.passdownDisplay)
                Text("useful items found another home").font(.passdownSubheadline)
            }
            .foregroundStyle(Color.onBrand)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.md)
            .background(Color.brand, in: RoundedRectangle(cornerRadius: Radius.lg))
            .listRowSeparator(.hidden)
            .accessibilityElement(children: .combine)
            ForEach(viewModel.completedListings) { listing in
                MyListingRow(viewModel: viewModel, listing: listing)
            }
        }
        .refreshable { await viewModel.load() }
    }
}

private struct MyListingRow: View {
    @ObservedObject var viewModel: MyListingsViewModel
    let listing: Listing

    var body: some View {
        StatusListRow(
            title: Text(verbatim: listing.title),
            detail: detail,
            thumbnail: ListingThumbnail(url: viewModel.photoURL(for: listing), category: listing.category, tint: listing.sortedOptions.first ?? .free),
            isMuted: viewModel.isExpired(listing)
        ) {
            statusBadge
            if listing.status == .active {
                ForEach(listing.sortedOptions, id: \.self) { option in
                    ExchangeOptionBadge(option: option, priceDollars: listing.priceDollars)
                }
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if viewModel.isExpired(listing) {
            TagBadge("Expired", tone: .neutral)
        } else {
            switch listing.status {
            case .active: TagBadge("Active", tone: .brand)
            case .reserved where viewModel.needsCompletion(listing): TagBadge("Exchange scheduled", systemImage: "clock", tone: .deadline)
            case .reserved: TagBadge("Pending trade", systemImage: "clock", tone: .deadline)
            case .passedDown where viewModel.isTraded(listing): TagBadge("Traded", systemImage: "arrow.left.arrow.right", tone: .brand)
            case .passedDown: TagBadge("Passed Down", systemImage: "checkmark", tone: .brand)
            case .withdrawn: TagBadge("Withdrawn", tone: .neutral)
            }
        }
    }

    private var detail: Text {
        let date = listing.availableUntil.formatted(.dateTime.month(.abbreviated).day())
        if viewModel.isExpired(listing) {
            return Text("Ended \(listing.availableUntil.formatted(date: .abbreviated, time: .omitted))")
        }
        switch listing.status {
        case .active:
            return Text("^[\(viewModel.pendingCount(for: listing)) offer](inflect: true) · ^[\(viewModel.daysLeft(for: listing)) day](inflect: true) left")
        case .reserved:
            guard let accepted = viewModel.acceptedOffer(for: listing) else { return Text("Part of an accepted trade") }
            return Text(verbatim: accepted.acceptedRowText)
        case .passedDown:
            if viewModel.isTraded(listing) { return Text("Closed automatically · \(date)") }
            guard let accepted = viewModel.acceptedOffer(for: listing) else { return Text(verbatim: date) }
            return Text("Exchanged with \(accepted.bidder.firstName) · \(date)")
        case .withdrawn:
            return Text(verbatim: date)
        }
    }
}

/// Figma's "Did the exchange happen?" card under a reserved listing.
private struct CompletionCard: View {
    let onMarkPassedDown: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Image(systemName: "checkmark.circle").accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Did the exchange happen?").font(.passdownHeadline)
                    Text("This closes every item in the accepted trade.").font(.passdownFootnote)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.brand)
            Button(action: onMarkPassedDown) { Text("Mark Passed Down") }
                .buttonStyle(.primary)
        }
        .padding(Spacing.md)
        .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.md))
    }
}

/// The "Passed down." result with the new exchange count.
private struct PassedDownView: View {
    let result: PassedDownResult
    let exchange: OfferSummary?
    let services: AppServices
    let onViewCompleted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isRating = false

    var body: some View {
        ResultScreen(
            tone: .success,
            systemImage: "checkmark",
            title: Text("Passed down."),
            message: Text("\(result.closedTitles.formatted(.list(type: .and))) closed automatically. Exchange counts went up for both of you."),
            accessory: {
                VStack(spacing: Spacing.xxs) {
                    Text(result.exchangeCount, format: .number).font(.passdownDisplay)
                    Text("completed exchanges").font(.passdownFootnote)
                }
                .foregroundStyle(Color.brand)
                .padding(.horizontal, Spacing.xxl)
                .padding(.vertical, Spacing.md)
                .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.lg))
                .accessibilityElement(children: .combine)
            },
            actions: {
                if let exchange {
                    Button { isRating = true } label: { Text("Rate \(exchange.bidder.firstName)") }
                        .buttonStyle(.primary)
                }
                Button {
                    onViewCompleted()
                    dismiss()
                } label: {
                    Text("View completed items")
                }
                .buttonStyle(.secondary)
            }
        )
        .fullScreenCover(isPresented: $isRating) {
            if let exchange {
                RatingView(viewModel: RatingViewModel(exchange: exchange, ratee: exchange.bidder, safetyService: services.safety))
            }
        }
    }
}

@MainActor
private func previewMyListings() -> some View {
    let services = AppServices.dummy()
    return MyListingsView(
        viewModel: MyListingsViewModel(listingService: services.listing, offerService: services.offers),
        viewer: PreviewData.jordan,
        services: services,
        onCreate: {}
    )
}

#Preview("Light") { previewMyListings() }
#Preview("Empty, Dark") {
    MyListingsView(
        viewModel: MyListingsViewModel(listingService: MockListingService(), offerService: MockOfferService()),
        viewer: PreviewData.jordan,
        services: AppServices.dummy(),
        onCreate: {}
    )
    .preferredColorScheme(.dark)
}
#Preview("XXXL") { previewMyListings().dynamicTypeSize(.accessibility5) }
