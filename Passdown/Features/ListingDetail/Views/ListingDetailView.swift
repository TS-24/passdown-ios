import SwiftUI

/// A listing's full detail, with sticky actions that depend on its options and who's looking.
struct ListingDetailView: View {
    @StateObject private var viewModel: ListingDetailViewModel
    private let services: AppServices
    @Environment(\.editListing) private var editListing
    @Environment(\.dismiss) private var dismiss
    @State private var isBuildingOffer = false
    @State private var isConfirmingWithdraw = false
    @State private var isEditingVisibility = false
    @State private var isFindingTrades = false

    init(viewModel: @autoclosure @escaping () -> ListingDetailViewModel, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.services = services
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ListingHeroPhoto(viewModel: viewModel)
                ListingDetailContent(viewModel: viewModel)
                    .padding(Spacing.md)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            ListingActionBar(viewModel: viewModel, onAction: handle)
        }
        .toolbar {
            if viewModel.listing.ownerID != viewModel.viewerID {
                ToolbarItem(placement: .topBarTrailing) {
                    ReportButton(target: viewModel.item.seller, listingID: viewModel.listing.id, services: services, onFinished: { dismiss() })
                }
            }
        }
        .fullScreenCover(isPresented: $isBuildingOffer) {
            OfferBuilderView(
                viewModel: OfferBuilderViewModel(
                    listing: viewModel.item,
                    bidderID: viewModel.viewerID,
                    bidderRole: viewModel.viewerRole,
                    offerService: services.offers,
                    listingService: services.listing
                ),
                onSent: viewModel.didSendOffer
            )
        }
        .navigationDestination(isPresented: $isEditingVisibility) {
            VisibilityView(
                viewModel: VisibilityViewModel(listing: viewModel.item, communityService: services.community),
                onSaved: { Task { await viewModel.refresh() } }
            )
        }
        .navigationDestination(isPresented: $isFindingTrades) {
            TradeMatchesView(
                viewModel: TradeMatchesViewModel(item: viewModel.item, searchService: services.search),
                viewerID: viewModel.viewerID,
                viewerRole: viewModel.viewerRole,
                services: services
            )
        }
        .confirmationDialog(Text("Withdraw this listing?"), isPresented: $isConfirmingWithdraw, titleVisibility: .visible) {
            Button("Withdraw listing", role: .destructive) {
                Task { await viewModel.withdrawListing() }
            }
        } message: {
            Text("It leaves Discover, and everyone with an open offer is told it closed.")
        }
        .task { await viewModel.refresh() }
    }

    private func handle(_ action: ListingDetailAction) {
        switch action {
        case .listing(.claim): Task { await viewModel.claim() }
        case .listing(.buy): Task { await viewModel.requestToBuy() }
        case .listing(.makeOffer): isBuildingOffer = true
        case .listing(.viewOffers), .listing(.ownerMenu): break
        case .edit: editListing(viewModel.listing)
        case .visibility: isEditingVisibility = true
        case .tradeMatches: isFindingTrades = true
        case .withdraw: isConfirmingWithdraw = true
        }
    }
}

/// What the action bar asks the screen to do; owner menu items are separate from the listing's own actions.
private enum ListingDetailAction {
    case listing(ListingAction)
    case edit, visibility, tradeMatches, withdraw
}

/// Swipes through every photo; tapping one opens them full screen.
private struct ListingHeroPhoto: View {
    @ObservedObject var viewModel: ListingDetailViewModel
    @State private var selectedPhoto = 0
    @State private var isShowingGallery = false

    private static let heroAspectRatio: CGFloat = 4.0 / 3.0

    var body: some View {
        photos
            .aspectRatio(Self.heroAspectRatio, contentMode: .fit)
            .overlay(alignment: .topTrailing) {
                if viewModel.photoURLs.count > 1 {
                    Text("\(selectedPhoto + 1) of \(viewModel.photoURLs.count)")
                        .font(.passdownSubheadlineEmphasized)
                        .foregroundStyle(Color.ink)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(Color.surface, in: Capsule())
                        .padding(Spacing.md)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .bottomLeading) {
                Label {
                    Text(verbatim: viewModel.deadlineFormatter.availability(until: viewModel.listing.availableUntil, now: viewModel.currentDate))
                } icon: {
                    Image(systemName: "clock")
                }
                .font(.passdownSubheadlineEmphasized)
                .foregroundStyle(Color.ink)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(Color.surface, in: Capsule())
                .padding(Spacing.md)
            }
            .fullScreenCover(isPresented: $isShowingGallery) {
                PhotoGalleryView(urls: viewModel.photoURLs, selection: $selectedPhoto)
            }
    }

    @ViewBuilder
    private var photos: some View {
        let tint = viewModel.listing.sortedOptions.first ?? .free
        if viewModel.photoURLs.isEmpty {
            ListingThumbnail(url: nil, category: viewModel.listing.category, tint: tint, cornerRadius: 0)
        } else {
            TabView(selection: $selectedPhoto) {
                ForEach(viewModel.photoURLs.indices, id: \.self) { index in
                    Button { isShowingGallery = true } label: {
                        ListingThumbnail(url: viewModel.photoURLs[index], category: viewModel.listing.category, tint: tint, cornerRadius: 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Photo \(index + 1) of \(viewModel.photoURLs.count)"))
                    .accessibilityHint(Text("Opens the photos full screen"))
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }
}

private struct ListingDetailContent: View {
    @ObservedObject var viewModel: ListingDetailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            FlowLayout {
                ForEach(viewModel.listing.sortedOptions, id: \.self) { option in
                    ExchangeOptionBadge(option: option, priceDollars: viewModel.listing.priceDollars)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: viewModel.listing.title)
                    .passdownTitleStyle()
                    .accessibilityAddTraits(.isHeader)
                PriceText(price: viewModel.listing.priceState, font: .passdownTitle2)
                subline
            }
            NavigationLink(value: viewModel.item.seller) {
                UserSummaryRow(user: viewModel.item.seller, trailing: viewModel.item.seller.rating.map { Text("\($0.formatted(.number.precision(.fractionLength(1)))) ★") })
            }
            .buttonStyle(.plain)
            if !viewModel.listing.description.isEmpty {
                Text(verbatim: viewModel.listing.description)
                    .font(.passdownBody)
            }
            DeadlinePanel(
                title: viewModel.deadlineFormatter.pickupBy(viewModel.listing.availableUntil, now: viewModel.currentDate),
                subtitle: viewModel.deadlineDetail,
                isUrgent: viewModel.isUrgent
            )
            if viewModel.showsPaymentNotice {
                NoticeCard.payment
            }
            if let myOffer = viewModel.myOffer {
                RequestSentBanner(offer: myOffer)
            }
            if let error = viewModel.requestError {
                NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
            }
        }
    }

    private var subline: some View {
        let parts = [String(localized: viewModel.listing.condition.displayName), String(localized: viewModel.listing.category.displayName), viewModel.pickupAreaName]
        return Text(verbatim: parts.compactMap { $0 }.joined(separator: " · "))
            .font(.passdownSubheadline)
            .foregroundStyle(Color.muted)
    }
}

/// The sticky bottom bar. Labels follow Figma: a lone Sell reads "Request to buy", beside others it's "Buy".
private struct ListingActionBar: View {
    @ObservedObject var viewModel: ListingDetailViewModel
    let onAction: (ListingDetailAction) -> Void

    var body: some View {
        let actionSet = viewModel.actionSet
        Group {
            if let myOffer = viewModel.myOffer, myOffer.offer.status == .accepted {
                NavigationLink(value: ChatRoute.offer(myOffer.id)) {
                    Text("Open chat with \(viewModel.item.seller.firstName)")
                }
                .buttonStyle(.primary)
            } else if viewModel.myOffer != nil {
                Button {} label: { Text("Waiting for \(viewModel.item.seller.firstName)") }
                    .buttonStyle(.primary)
                    .disabled(true)
            } else if actionSet.actions.isEmpty {
                NoticeCard(kind: .warning, message: closedMessage(actionSet.closedReason))
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.xs) { buttons(for: actionSet.actions) }
                    VStack(spacing: Spacing.xs) { buttons(for: actionSet.actions) }
                }
            }
        }
        .padding(Spacing.md)
        .background(.bar)
    }

    @ViewBuilder
    private func buttons(for actions: [ListingAction]) -> some View {
        ForEach(actions, id: \.self) { action in
            switch action {
            case .ownerMenu:
                OwnerMenuButton(onAction: onAction)
            case .viewOffers:
                NavigationLink(value: OfferBoardRoute(listing: viewModel.item)) {
                    Text(viewModel.item.responseCount > 0 ? "View offers (\(viewModel.item.responseCount))" : "View offers")
                }
                .buttonStyle(.primary)
            case .buy where actions.count > 1:
                Button { onAction(.listing(action)) } label: { Text(title(for: action, among: actions)) }
                    .buttonStyle(.secondary(isLoading: viewModel.isSendingRequest))
            default:
                Button { onAction(.listing(action)) } label: { Text(title(for: action, among: actions)) }
                    .buttonStyle(.primary(isLoading: viewModel.isSendingRequest))
            }
        }
    }

    private func title(for action: ListingAction, among actions: [ListingAction]) -> LocalizedStringResource {
        switch action {
        case .claim: "Claim for free"
        case .buy(let price) where actions.count == 1: "Request to buy for \(price.formatted(.dollars))"
        case .buy(let price): "Buy for \(price.formatted(.dollars))"
        case .makeOffer: "Make an offer"
        case .viewOffers: "View offers"
        case .ownerMenu: "More"
        }
    }

    private func closedMessage(_ reason: ListingClosedReason?) -> LocalizedStringResource {
        switch reason {
        case .biddingClosed: "Bidding has closed on this listing."
        case .expired: "This listing has ended."
        case .unavailable, nil: "This item isn't available anymore."
        }
    }
}

private struct OwnerMenuButton: View {
    let onAction: (ListingDetailAction) -> Void

    var body: some View {
        Menu {
            Button("Edit listing", systemImage: "pencil") { onAction(.edit) }
            Button("Visibility", systemImage: "person.2") { onAction(.visibility) }
            Button("What can I trade this for?", systemImage: "arrow.left.arrow.right") { onAction(.tradeMatches) }
            Button("Withdraw listing", systemImage: "xmark.circle", role: .destructive) { onAction(.withdraw) }
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .frame(minWidth: Size.buttonHeight, minHeight: Size.buttonHeight)
        }
        .buttonStyle(.secondary)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(Text("Listing options"))
    }
}

/// Figma's success banner after a claim, buy request, or offer.
private struct RequestSentBanner: View {
    let offer: OfferSummary

    var body: some View {
        let seller = offer.listing.seller.firstName
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: offer.offer.status == .accepted ? "checkmark.seal" : "checkmark")
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(.passdownHeadline)
                Text(offer.offer.status == .accepted ? "\(seller) accepted. Plan a public meetup to finish the exchange." : "\(seller) will confirm before chat opens.")
                    .font(.passdownSubheadline)
            }
        }
        .foregroundStyle(Color.brand)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }

    private var title: LocalizedStringResource {
        switch (offer.offer.kind, offer.offer.status) {
        case (.claim, .accepted), (.buy, .accepted), (.offer, .accepted): "Request accepted"
        case (.claim, _): "Claim request sent"
        case (.buy, _): "Buy request sent"
        case (.offer, _): "Offer sent"
        }
    }
}

@MainActor
private func previewDetail(_ listing: Listing, seller: Profile, viewer: Profile = PreviewData.ava) -> some View {
    let backend = DummyBackend()
    return NavigationStack {
        ListingDetailView(
            viewModel: ListingDetailViewModel(
                item: FeedListing(listing: listing, seller: UserSummary(seller)),
                viewerID: viewer.id,
                campus: DummySeed.campus,
                feedService: backend,
                offerService: backend,
                campusService: backend,
                listingService: backend
            ),
            services: AppServices.dummy()
        )
    }
}

#Preview("Multi-option, Light") { previewDetail(PreviewData.fridge, seller: PreviewData.jordan) }
#Preview("Free, Dark") { previewDetail(PreviewData.bins, seller: PreviewData.jordan).preferredColorScheme(.dark) }
#Preview("Own, XXXL") { previewDetail(PreviewData.fridge, seller: PreviewData.jordan, viewer: PreviewData.jordan).dynamicTypeSize(.accessibility5) }
