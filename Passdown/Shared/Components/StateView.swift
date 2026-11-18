import SwiftUI

/// Empty and error states, with an optional recovery action.
struct StateView: View {
    enum Kind {
        case empty, error
    }

    let kind: Kind
    let title: LocalizedStringResource
    var message: LocalizedStringResource?
    var systemImage: String?
    var actionTitle: LocalizedStringResource?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).font(.passdownTitle2)
            } icon: {
                Image(systemName: systemImage ?? kind.defaultSystemImage)
                    .foregroundStyle(kind == .error ? Color.deadline : Color.brand)
            }
        } description: {
            if let message {
                Text(message).font(.passdownBody)
            }
        } actions: {
            if let actionTitle, let action {
                actionButton(actionTitle, action: action)
            }
        }
    }

    @ViewBuilder
    private func actionButton(_ title: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        switch kind {
        case .empty:
            Button(action: action) { Text(title) }.buttonStyle(.primary)
        case .error:
            Button(action: action) { Text(title) }.buttonStyle(.secondary)
        }
    }
}

private extension StateView.Kind {
    var defaultSystemImage: String {
        switch self {
        case .empty: "tray"
        case .error: "wifi.exclamationmark"
        }
    }
}

private struct StateViewGallery: View {
    var body: some View {
        VStack {
            StateView(kind: .empty, title: "Nothing here yet", message: "Be the first to pass something down.", actionTitle: "Create listing") {}
            StateView(kind: .error, title: "Couldn't load listings", message: "Check your connection and try again.", actionTitle: "Retry") {}
        }
    }
}

#Preview("Light") { StateViewGallery() }
#Preview("Dark") { StateViewGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ScrollView { StateViewGallery() }.dynamicTypeSize(.accessibility5) }
