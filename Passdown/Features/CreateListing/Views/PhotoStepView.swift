import OSLog
import PhotosUI
import SwiftUI

struct PhotoStepView: View {
    @ObservedObject var viewModel: CreateListingViewModel

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isCameraPresented = false
    @State private var isLoadingPhotos = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            CreateStepHeader(title: "Add photos", subtitle: "Up to 20. The first one is the cover. Good light helps it go faster.")
            if viewModel.draft.photos.isEmpty {
                PhotoPlaceholder(isLoading: isLoadingPhotos)
            } else {
                DraftPhotoGrid(viewModel: viewModel, isLoading: isLoadingPhotos)
            }
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: viewModel.remainingPhotoSlots,
                selectionBehavior: .ordered,
                matching: .images,
                photoLibrary: .shared()
            ) {
                Label("Choose from library", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(.secondary)
            .disabled(!viewModel.canAddPhotos)
            if CameraPicker.isAvailable {
                Button("Take a photo", systemImage: "camera") { isCameraPresented = true }
                    .buttonStyle(.secondary)
                    .disabled(!viewModel.canAddPhotos)
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-uiTestPhotoFixture") {
                Button("Use sample photo") { viewModel.addPhotos([UITestSupport.samplePhotoData()]) }
                    .buttonStyle(.secondary)
            }
            #endif
        }
        .task(id: pickerItems) { await loadPickedPhotos() }
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraPicker { data in viewModel.addPhotos([data]) }
                .ignoresSafeArea()
        }
    }

    /// Adds the picks in the order they were tapped, then clears the selection so the next pick adds more.
    private func loadPickedPhotos() async {
        guard !pickerItems.isEmpty else { return }
        isLoadingPhotos = true
        defer { isLoadingPhotos = false }
        var picked: [Data] = []
        for item in pickerItems {
            do {
                if let data = try await item.loadTransferable(type: Data.self) {
                    picked.append(data)
                }
            } catch {
                Logger.app.error("Loading a picked photo failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        viewModel.addPhotos(picked)
        pickerItems = []
    }
}

private struct PhotoPlaceholder: View {
    let isLoading: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.lg).fill(Color.brandSoft)
            if isLoading {
                ProgressView()
            } else {
                Label("No photos yet", systemImage: "camera")
                    .font(.passdownHeadline)
                    .foregroundStyle(Color.brand)
            }
        }
        .aspectRatio(Size.photoPreviewAspectRatio, contentMode: .fit)
    }
}

private struct DraftPhotoGrid: View {
    @ObservedObject var viewModel: CreateListingViewModel
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.photoTileMinWidth), spacing: Spacing.xs)], spacing: Spacing.xs) {
                ForEach(Array(viewModel.draft.photos.enumerated()), id: \.element.id) { index, photo in
                    DraftPhotoTile(photo: photo, url: viewModel.thumbnailURL(for: photo), number: index + 1) {
                        viewModel.removePhoto(id: photo.id)
                    }
                }
                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            Text("\(viewModel.draft.photos.count) of \(ListingDraft.maxPhotoCount) photos")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
    }
}

/// A square photo with a remove button; the first one is marked as the cover.
private struct DraftPhotoTile: View {
    let photo: DraftPhoto
    let url: URL?
    let number: Int
    let onRemove: () -> Void

    private var isCover: Bool { number == 1 }

    var body: some View {
        DraftPhotoImage(photo: photo, url: url)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.sm))
            .accessibilityElement()
            .accessibilityLabel(isCover ? Text("Photo \(number), cover") : Text("Photo \(number)"))
            .overlay(alignment: .bottomLeading) {
                if isCover {
                    Text("Cover")
                        .font(.passdownBadge)
                        .foregroundStyle(Color.onBrand)
                        .padding(.horizontal, Spacing.xs)
                        .padding(.vertical, Spacing.xxs)
                        .background(Color.brand, in: Capsule())
                        .padding(Spacing.xs)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.passdownTitle2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.black.opacity(Opacity.muted))
                        .frame(minWidth: Size.minTapTarget, minHeight: Size.minTapTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Remove photo \(number)"))
            }
    }
}

/// Picked photos are decoded at thumbnail size, never full resolution; photos already on the listing load by URL.
private struct DraftPhotoImage: View {
    let photo: DraftPhoto
    let url: URL?

    @Environment(\.displayScale) private var displayScale
    @State private var thumbnail: UIImage?

    var body: some View {
        // Overlays size to the tile, so a non-square photo fills it instead of widening it.
        Rectangle()
            .fill(Color.brandSoft)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                } else if let url {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        ProgressView()
                    }
                }
            }
            .task(id: photo.id) { await prepareThumbnail() }
    }

    private func prepareThumbnail() async {
        guard let data = photo.data, let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return }
        // The tile can grow to about twice its minimum width before the grid adds a column.
        let side = Size.photoTileMinWidth * 2 * displayScale
        let scale = side / min(image.size.width, image.size.height)
        thumbnail = await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * scale, height: image.size.height * scale))
    }
}

#if DEBUG
#Preview("With photos") {
    let viewModel = CreateListingViewModel(
        ownerID: PreviewData.jordanID,
        listingService: MockListingService(),
        campusService: MockCampusService(),
        imageProcessor: PassthroughImageProcessor(),
        draftStore: InMemoryListingDraftStore()
    )
    viewModel.addPhotos(Array(repeating: UITestSupport.samplePhotoData(), count: 5))
    return ScrollView { PhotoStepView(viewModel: viewModel).padding(Spacing.md) }
}
#endif
