import SwiftUI

/// Rate the other person after a passed-down exchange, then a thank-you with their updated rating.
struct RatingView: View {
    @StateObject private var viewModel: RatingViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: @autoclosure @escaping () -> RatingViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        NavigationStack {
            if let profile = viewModel.updatedProfile {
                ResultScreen(
                    tone: .success,
                    systemImage: "checkmark",
                    title: Text("Thanks for sharing."),
                    message: Text("Your \(viewModel.stars)-star rating is now part of \(viewModel.ratee.firstName)'s profile."),
                    accessory: {
                        UserSummaryRow(user: profile.user, trailing: Text("\(profile.rating.ratingText) ★ · ^[\(profile.exchangeCount) exchange](inflect: true)"), showsChevron: false)
                            .padding(.horizontal, Spacing.md)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
                    },
                    actions: {
                        Button { dismiss() } label: { Text("Done") }.buttonStyle(.primary)
                    }
                )
            } else {
                RatingForm(viewModel: viewModel)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark") { dismiss() }
                        }
                    }
            }
        }
    }
}

private struct RatingForm: View {
    @ObservedObject var viewModel: RatingViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.md) {
                TagBadge("Passed Down", systemImage: "checkmark", tone: .brand)
                Text("How was your exchange with \(viewModel.ratee.firstName)?")
                    .passdownTitleStyle()
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                VerificationBadge(level: viewModel.ratee.verification)
                StarPicker(stars: $viewModel.stars)
                TextField(text: $viewModel.feedback, prompt: Text("On time and friendly."), axis: .vertical) {
                    Text("Optional feedback")
                }
                .lineLimit(3...6)
                .textFieldStyle(.passdown)
                .accessibilityLabel(Text("Optional feedback"))
                NoticeCard(kind: .info, message: "Rate the person and the meetup, not the value of the item.")
                if let error = viewModel.error {
                    NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
                }
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Rate the exchange"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.xs) {
                Button { Task { await viewModel.publish() } } label: { Text("Publish rating") }
                    .buttonStyle(.primary(isLoading: viewModel.isPublishing))
                    .disabled(!viewModel.canPublish)
                Button { dismiss() } label: { Text("Skip for now") }
                    .buttonStyle(.secondary)
            }
            .padding(Spacing.md)
            .background(.bar)
        }
    }
}

/// Five tappable stars that VoiceOver adjusts as a single value.
private struct StarPicker: View {
    @Binding var stars: Int

    var body: some View {
        VStack(spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                ForEach(Rating.starRange, id: \.self) { value in
                    Button { stars = value } label: {
                        Image(systemName: value <= stars ? "star.fill" : "star")
                            .font(.passdownTitle)
                            .foregroundStyle(value <= stars ? Color.deadline : Color.muted)
                            .frame(minWidth: Size.minTapTarget, minHeight: Size.minTapTarget)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(label).font(.passdownHeadline)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Rating"))
        .accessibilityValue(Text("^[\(stars) star](inflect: true)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: stars = min(stars + 1, Rating.starRange.upperBound)
            case .decrement: stars = max(stars - 1, Rating.starRange.lowerBound)
            @unknown default: break
            }
        }
    }

    private var label: LocalizedStringResource {
        switch stars {
        case 5: "Great exchange"
        case 4: "Good exchange"
        case 3: "It was okay"
        case 1, 2: "Not great"
        default: "Tap to rate"
        }
    }
}

@MainActor
private func previewRating() -> some View {
    let exchange = OfferSummary(
        offer: Offer(id: DummySeed.Offers.noahBuysTextbook, listingID: PreviewData.textbook.id, bidderID: DummySeed.Cast.noah.id, kind: .buy, cashDollars: 15, itemIDs: [], note: "", status: .accepted, createdAt: .now),
        listing: FeedListing(listing: PreviewData.textbook, seller: UserSummary(PreviewData.jordan)), bidder: UserSummary(DummySeed.Cast.noah), items: []
    )
    return RatingView(viewModel: RatingViewModel(exchange: exchange, ratee: exchange.bidder, safetyService: DummyBackend()))
}

#Preview("Light") { previewRating() }
#Preview("Dark") { previewRating().preferredColorScheme(.dark) }
#Preview("XXXL") { previewRating().dynamicTypeSize(.accessibility5) }
