import SwiftUI

/// The pickup deadline, with a second line for bidding or claim rules. Urgent under 24 hours.
struct DeadlinePanel: View {
    let title: String
    var subtitle: String?
    var isUrgent = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: "clock")
                .font(.passdownHeadline)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).font(.passdownHeadline)
                if let subtitle {
                    Text(verbatim: subtitle).font(.passdownSubheadline)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isUrgent ? Color.deadline : Color.brand)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(isUrgent ? Color.deadlineSoft : Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }
}

private struct DeadlinePanelGallery: View {
    var body: some View {
        VStack(spacing: Spacing.sm) {
            DeadlinePanel(title: "Pass down by May 9 at 5:00 PM ET", subtitle: "Bidding closes May 8 at 8:00 PM ET")
            DeadlinePanel(title: "Available until 8:00 PM ET today", subtitle: "Claim requests need Chris's confirmation.", isUrgent: true)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { DeadlinePanelGallery() }
#Preview("Dark") { DeadlinePanelGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { DeadlinePanelGallery().dynamicTypeSize(.accessibility5) }
