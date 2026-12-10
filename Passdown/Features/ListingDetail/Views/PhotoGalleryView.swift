import SwiftUI

/// A listing's photos full screen: swipe between them, pinch or double-tap to zoom.
struct PhotoGalleryView: View {
    let urls: [URL]
    @Binding var selection: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(urls.indices, id: \.self) { index in
                    ZoomablePhoto(url: urls[index])
                        .accessibilityLabel(Text("Photo \(index + 1) of \(urls.count)"))
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(Text("\(selection + 1) of \(urls.count)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct ZoomablePhoto: View {
    let url: URL
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero

    private static let maxScale: CGFloat = 4
    private static let doubleTapScale: CGFloat = 2.5

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            ProgressView()
        }
        .scaleEffect(scale * pinch)
        .offset(x: offset.width + drag.width, y: offset.height + drag.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { withAnimation { zoom(to: scale > 1 ? 1 : Self.doubleTapScale) } }
        .simultaneousGesture(
            MagnifyGesture()
                .updating($pinch) { value, pinch, _ in pinch = value.magnification }
                .onEnded { value in withAnimation { zoom(to: min(max(scale * value.magnification, 1), Self.maxScale)) } }
        )
        // Panning only while zoomed, so a swipe at normal size still moves to the next photo.
        .gesture(
            DragGesture()
                .updating($drag) { value, drag, _ in drag = value.translation }
                .onEnded { value in
                    offset.width += value.translation.width
                    offset.height += value.translation.height
                },
            including: scale > 1 ? .all : .subviews
        )
        .accessibilityAddTraits(.isImage)
    }

    private func zoom(to newScale: CGFloat) {
        scale = newScale
        if newScale == 1 { offset = .zero }
    }
}

#Preview("Light") {
    PhotoGalleryView(urls: DummySeed.Photos.urlsByPath.values.sorted { $0.absoluteString < $1.absoluteString }, selection: .constant(0))
}

#Preview("XXXL") {
    PhotoGalleryView(urls: [], selection: .constant(0)).dynamicTypeSize(.accessibility5)
}
