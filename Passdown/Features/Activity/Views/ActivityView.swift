import SwiftUI

/// A sent offer opened from Activity (bidder side).
struct SentOfferRoute: Hashable {
    let offerID: UUID
}

/// What needs your response, what's waiting on someone else, what's ready for pickup, and what's done.
/// Pushed from Profile, whose stack registers the listing and chat destinations.
struct ActivityView: View {
    @StateObject private var viewModel: ActivityViewModel
    @State private var linkedOffer: SentOfferRoute?
    /// `.task` runs again after popping back, so the link opens only once.
    @State private var didOpenLink = false
    private let linkedOfferID: UUID?
    private let services: AppServices

    /// `linkedOfferID` opens that sent offer right away, for a notification or link.
    init(viewModel: @autoclosure @escaping () -> ActivityViewModel, services: AppServices, linkedOfferID: UUID? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.services = services
        self.linkedOfferID = linkedOfferID
    }

    var body: some View {
        ActivityContent(viewModel: viewModel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.canvas)
            .navigationTitle(Text("Activity"))
            .navigationDestination(for: SentOfferRoute.self) { route in
                SentOfferDetailView(offerID: route.offerID, viewModel: viewModel)
            }
            .navigationDestination(for: ReceivedOfferRoute.self) { route in
                ReviewOfferView(offer: route.offer, services: services)
            }
            .navigationDestination(item: $linkedOffer) { route in
                SentOfferDetailView(offerID: route.offerID, viewModel: viewModel)
            }
            .task {
                await viewModel.load()
                guard let linkedOfferID, !didOpenLink else { return }
                didOpenLink = true
                linkedOffer = SentOfferRoute(offerID: linkedOfferID)
            }
    }
}

private struct ActivityContent: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        switch viewModel.loadState {
        case .loading where viewModel.sections.isEmpty:
            ProgressView()
        case .failed where viewModel.sections.isEmpty:
            StateView(kind: .error, title: "Couldn't load your activity", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case _ where viewModel.sections.isEmpty:
            StateView(kind: .empty, title: "Nothing needs you right now", message: "Offers you send or receive, and pickups you plan, show up here.", systemImage: "tray")
        default:
            List(viewModel.sections) { section in
                Section {
                    ForEach(section.items) { item in
                        ActivityLink(item: item)
                    }
                } header: {
                    Text(section.kind.title)
                        .font(.passdownHeadline)
                        .foregroundStyle(Color.ink)
                        .textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .scrollContentBackground(.hidden)
            .refreshable { await viewModel.load() }
        }
    }
}

private struct ActivityLink: View {
    let item: ActivityItem

    var body: some View {
        switch item.destination {
        case .receivedOffer(let offer):
            NavigationLink(value: ReceivedOfferRoute(offer: offer)) { ActivityRow(item: item) }
        case .sentOffer(let offerID):
            NavigationLink(value: SentOfferRoute(offerID: offerID)) { ActivityRow(item: item) }
        case .chat(let chatID):
            NavigationLink(value: ChatRoute.chat(chatID)) { ActivityRow(item: item) }
        }
    }
}

/// Item name first, then what happened, then a labeled status and the one next step.
private struct ActivityRow: View {
    let item: ActivityItem

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .top, spacing: Spacing.sm) {
                ListingThumbnail(url: item.thumbnail.coverPhotoURL, category: item.thumbnail.listing.category, tint: item.thumbnail.listing.sortedOptions.first ?? .free)
                    .frame(width: Size.thumbnail, height: Size.thumbnail)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: item.title)
                        .font(.passdownHeadline)
                        .foregroundStyle(Color.ink)
                    Text(verbatim: item.detail)
                        .font(.passdownSubheadline)
                        .foregroundStyle(Color.ink)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.xs) {
                    ActivityStatusBadge(status: item.status)
                    Spacer(minLength: Spacing.xs)
                    ActionCapsule(title: item.actionTitle)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ActivityStatusBadge(status: item.status)
                    ActionCapsule(title: item.actionTitle)
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

private struct ActionCapsule: View {
    let title: String

    var body: some View {
        Text(verbatim: title)
            .font(.passdownSubheadlineEmphasized)
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: Size.minTapTarget)
            .background(Color.brand, in: Capsule())
    }
}

/// The status in words with an icon, so color is never the only signal.
private struct ActivityStatusBadge: View {
    let status: ActivityItem.Status

    var body: some View {
        switch status {
        case .needsResponse: TagBadge("Needs your reply", systemImage: "exclamationmark.circle", tone: .deadline)
        case .waiting: TagBadge("Waiting", systemImage: "hourglass", tone: .neutral)
        case .accepted: TagBadge("Accepted", systemImage: "checkmark.circle", tone: .brand)
        case .passedDown: TagBadge("Passed down", systemImage: "checkmark.seal", tone: .trust)
        case .notChosen: TagBadge("Not chosen", systemImage: "xmark.circle", tone: .neutral)
        case .declined: TagBadge("Declined", systemImage: "xmark.circle", tone: .neutral)
        case .withdrawn: TagBadge("Withdrawn", systemImage: "arrow.uturn.backward", tone: .neutral)
        case .unavailable: TagBadge("Unavailable", systemImage: "exclamationmark.triangle", tone: .neutral)
        }
    }
}

extension ActivitySection.Kind {
    var title: LocalizedStringResource {
        switch self {
        case .needsResponse: "Needs your response"
        case .waitingForReply: "Waiting for a reply"
        case .readyForPickup: "Ready for pickup"
        case .done: "Done"
        }
    }
}

@MainActor
private func previewActivity() -> some View {
    let services = AppServices.dummy()
    return NavigationStack {
        ActivityView(viewModel: ActivityViewModel(offerService: services.offers, chatService: services.chats), services: services)
            .listingDestinations(viewer: PreviewData.jordan, services: services)
    }
}

#Preview("Light") { previewActivity() }
#Preview("Dark") { previewActivity().preferredColorScheme(.dark) }
#Preview("XXXL") { previewActivity().dynamicTypeSize(.accessibility5) }
