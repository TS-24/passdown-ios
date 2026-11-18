import SwiftUI

struct DeadlinesStepView: View {
    @ObservedObject var viewModel: CreateListingViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            CreateStepHeader(title: "Where and when?", subtitle: "Pick a public spot for pickup. After the deadline the listing comes down on its own.")
            SectionLabel("Pickup spot")
            PickupSpotList(areas: viewModel.campus?.areas ?? [], selection: $viewModel.draft.pickupAreaID)
            SectionLabel("Deadlines")
            if let availableUntil = Binding($viewModel.draft.availableUntil) {
                DeadlinePicker(title: "Available until", selection: availableUntil, earliest: viewModel.earliestDeadline)
            }
            if viewModel.showsBidDeadline, let bidDeadline = Binding($viewModel.draft.bidDeadline) {
                DeadlinePicker(title: "Stop accepting bids", selection: bidDeadline, earliest: viewModel.earliestDeadline)
            }
            // A missing spot only keeps Publish disabled; the list above already asks for it.
            ForEach(viewModel.errors(for: .deadlines).filter { $0 != .missingPickupSpot }, id: \.self) { error in
                FieldErrorText(error: error)
            }
            Text("Times are in campus time (\(viewModel.campusTimeZoneLabel)).")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
        // Pickers show campus time, not device time; the stored values stay absolute instants.
        .environment(\.timeZone, viewModel.campusTimeZone)
    }
}

private struct PickupSpotList: View {
    let areas: [CampusArea]
    @Binding var selection: UUID?

    var body: some View {
        if areas.isEmpty {
            ProgressView().frame(maxWidth: .infinity)
        } else {
            VStack(spacing: Spacing.xs) {
                ForEach(areas) { area in
                    SelectableRow(title: Text(verbatim: area.name), systemImage: "mappin.and.ellipse", isSelected: selection == area.id) {
                        selection = area.id
                    }
                }
            }
        }
    }
}

private struct DeadlinePicker: View {
    let title: LocalizedStringResource
    @Binding var selection: Date
    let earliest: Date

    var body: some View {
        DatePicker(selection: $selection, in: earliest..., displayedComponents: [.date, .hourAndMinute]) {
            Text(title).font(.passdownHeadline)
        }
        .padding(Spacing.md)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Color.line, lineWidth: Size.hairline)
        }
    }
}

@MainActor
private func previewViewModel(options: Set<ExchangeOption>, bidAfterAvailability: Bool = false) -> CreateListingViewModel {
    let viewModel = CreateListingViewModel(
        ownerID: PreviewData.jordanID,
        listingService: MockListingService(),
        campusService: MockCampusService(),
        imageProcessor: PassthroughImageProcessor(),
        draftStore: InMemoryListingDraftStore()
    )
    options.forEach(viewModel.toggle)
    viewModel.draft.availableUntil = .now.addingTimeInterval(CreateListingViewModel.defaultAvailability)
    if options.contains(.bid) {
        let leadTime = bidAfterAvailability ? -CreateListingViewModel.defaultBidLeadTime : CreateListingViewModel.defaultBidLeadTime
        viewModel.draft.bidDeadline = viewModel.draft.availableUntil?.addingTimeInterval(-leadTime)
    }
    return viewModel
}

#Preview("Free, Light") { ScrollView { DeadlinesStepView(viewModel: previewViewModel(options: [.free])).padding(Spacing.md) } }
#Preview("Invalid bid deadline, Dark") {
    ScrollView { DeadlinesStepView(viewModel: previewViewModel(options: [.sell, .bid], bidAfterAvailability: true)).padding(Spacing.md) }
        .preferredColorScheme(.dark)
}
#Preview("Bid, XXXL") {
    ScrollView { DeadlinesStepView(viewModel: previewViewModel(options: [.bid])).padding(Spacing.md) }
        .dynamicTypeSize(.accessibility5)
}
