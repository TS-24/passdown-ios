import MapKit
import SwiftUI

/// Full-screen meetup planning: a map of suggested public spots, the same spots as a list, and a time.
struct MeetupPlannerView: View {
    @StateObject private var viewModel: MeetupPlannerViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: @autoclosure @escaping () -> MeetupPlannerViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    SpotMap(spots: viewModel.spots, selectedSpotID: $viewModel.selectedSpotID)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Choose a public place")
                            .font(.passdownTitle2)
                            .accessibilityAddTraits(.isHeader)
                        Text("Suggestions only, not institutional approval or a safety guarantee.")
                            .font(.passdownFootnote)
                            .foregroundStyle(Color.muted)
                    }
                    ForEach(viewModel.spots) { spot in
                        SelectableRow(title: Text(verbatim: spot.name), subtitle: Text(verbatim: spot.note), isSelected: viewModel.selectedSpotID == spot.id) {
                            viewModel.selectedSpotID = spot.id
                        }
                    }
                    DatePicker(selection: $viewModel.time, in: Date()..., displayedComponents: [.date, .hourAndMinute]) {
                        Text("Propose a time").font(.passdownHeadline)
                    }
                    MeetupStatusNotice(viewModel: viewModel)
                }
                .padding(Spacing.md)
            }
            .background(Color.canvas)
            .navigationTitle(Text("Plan a meetup"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { actions }
            .task { await viewModel.load() }
        }
    }

    private var actions: some View {
        HStack(spacing: Spacing.xs) {
            ShareLink(item: viewModel.shareText) {
                Label("Share meetup", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.secondary)
            .disabled(viewModel.selectedSpot == nil)
            Button { Task { await viewModel.propose() } } label: { Text("Send proposal") }
                .buttonStyle(.primary(isLoading: viewModel.isSending))
                .disabled(!viewModel.canPropose)
        }
        .padding(Spacing.md)
        .background(.bar)
    }
}

/// The spots on a real map. The list below is the accessible way to choose; the map is a visual aid.
private struct SpotMap: View {
    let spots: [MeetupSpot]
    @Binding var selectedSpotID: UUID?

    private static let mapAspectRatio: CGFloat = 16.0 / 10.0

    var body: some View {
        Map(selection: $selectedSpotID) {
            ForEach(spots) { spot in
                Marker(spot.name, systemImage: "mappin", coordinate: CLLocationCoordinate2D(latitude: spot.lat, longitude: spot.lng))
                    .tint(Color.brand)
                    .tag(spot.id)
            }
        }
        .aspectRatio(Self.mapAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityHidden(true)
    }
}

private struct MeetupStatusNotice: View {
    @ObservedObject var viewModel: MeetupPlannerViewModel

    var body: some View {
        if viewModel.didFail {
            NoticeCard(kind: .danger, message: "Couldn't send the proposal. Check your connection and try again.")
        } else if let meetup = viewModel.meetup {
            switch meetup.status {
            case .proposed: NoticeCard(kind: .info, title: "Proposal sent", message: "\(viewModel.chat.otherPerson.firstName) will confirm in the chat.")
            case .confirmed: NoticeCard(kind: .payment, title: "\(viewModel.chat.otherPerson.firstName) confirmed the meetup", message: "Meet in public and pay only after you see the item.")
            case .declined: NoticeCard(kind: .warning, message: "\(viewModel.chat.otherPerson.firstName) asked for another time or place.")
            }
        } else {
            Label("Sharing sends the place, time, and \(viewModel.chat.otherPerson.firstName)'s first name, nothing else.", systemImage: "square.and.arrow.up")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
    }
}

@MainActor
private func previewPlanner() -> some View {
    let backend = DummyBackend()
    let summary = ChatSummary(
        chat: Chat(id: DummySeed.Chats.deskChatID, offerID: DummySeed.Offers.chrisBuysDesk, listingID: PreviewData.desk.id, participantIDs: [PreviewData.jordan.id, DummySeed.Cast.chris.id]),
        offer: OfferSummary(
            offer: Offer(id: DummySeed.Offers.chrisBuysDesk, listingID: PreviewData.desk.id, bidderID: DummySeed.Cast.chris.id, kind: .buy, cashDollars: 25, itemIDs: [], note: "", status: .accepted, createdAt: .now),
            listing: FeedListing(listing: PreviewData.desk, seller: UserSummary(PreviewData.jordan)), bidder: UserSummary(DummySeed.Cast.chris), items: []
        ),
        otherPerson: UserSummary(DummySeed.Cast.chris)
    )
    return MeetupPlannerView(viewModel: MeetupPlannerViewModel(chat: summary, campusTimeZone: DummySeed.campus.timeZone, safetyService: backend))
}

#Preview("Light") { previewPlanner() }
#Preview("Dark") { previewPlanner().preferredColorScheme(.dark) }
#Preview("XXXL") { previewPlanner().dynamicTypeSize(.accessibility5) }
