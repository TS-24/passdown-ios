import SwiftUI

/// An offer row you can drag left to reveal Decline.
///
/// A custom gesture rather than `.swipeActions`, which only works on `List` rows: Profile's card draws its
/// own rows so an offer leaving can animate at the card's pace (a `List` animates its rows quickly and
/// ignores the animation it's given). The rules live in `SwipeToDecline`; this view only draws them.
struct SwipeToDeclineRow<Content: View>: View {
    /// Only clearly deliberate drags start a swipe, so taps and small wobbles still open the offer.
    private static var minimumDragDistance: CGFloat { 20 }

    let onDecline: () -> Void
    @ViewBuilder let content: Content

    @State private var swipe = SwipeToDecline()
    /// Snaps back with the same short animation when a drag ends or a scroll takes over.
    @GestureState(resetTransaction: Transaction(animation: .snapBack)) private var dragTranslation = CGSize.zero

    private var offset: CGFloat { swipe.offset(forDrag: dragTranslation) }

    var body: some View {
        ZStack(alignment: .trailing) {
            if offset < 0 {
                DeclineButton(action: onDecline)
            }
            content
                .accessibilityAction(named: Text("Decline")) { onDecline() }
                .background(Color.surface)
                .overlay {
                    // While Decline shows, a tap on the row closes it instead of opening the offer.
                    if swipe.isRevealed {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(.snapBack) { swipe.close() } }
                            .accessibilityHidden(true)
                    }
                }
                .offset(x: offset)
        }
        .clipped()
        .simultaneousGesture(drag)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: Self.minimumDragDistance)
            .updating($dragTranslation) { value, translation, _ in translation = value.translation }
            .onEnded { value in
                withAnimation(.snapBack) { swipe.endDrag(value.translation) }
            }
    }
}

/// The red button a swipe uncovers.
private struct DeclineButton: View {
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            VStack(spacing: Spacing.xxs) {
                Image(systemName: "xmark")
                    .font(.passdownHeadline)
                Text("Decline")
                    .font(.passdownFootnote)
            }
            .foregroundStyle(.white)
            .frame(width: SwipeToDecline.buttonWidth)
            .frame(maxHeight: .infinity)
            .background(Color.danger)
        }
        .buttonStyle(.plain)
    }
}

private extension Animation {
    /// A row settling after a drag: quick, because the finger already did most of the moving.
    static let snapBack = Animation.smooth(duration: 0.25)
}
