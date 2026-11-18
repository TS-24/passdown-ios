import OSLog
import PhotosUI
import SwiftUI

struct PhotoStepView: View {
    @ObservedObject var viewModel: CreateListingViewModel

    @State private var pickerItem: PhotosPickerItem?
    @State private var isCameraPresented = false
    @State private var isLoadingPhoto = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            CreateStepHeader(title: "Add a photo", subtitle: "One clear photo is enough. Good light helps it go faster.")
            PhotoPreview(photoData: viewModel.draft.photoData, hasUploadedPhoto: viewModel.draft.uploadedPhotoPath != nil, isLoading: isLoadingPhoto)
            PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                Label("Choose from library", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(.secondary)
            if CameraPicker.isAvailable {
                Button("Take a photo", systemImage: "camera") { isCameraPresented = true }
                    .buttonStyle(.secondary)
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-uiTestPhotoFixture") {
                Button("Use sample photo") { viewModel.setPhoto(UITestSupport.samplePhotoData()) }
                    .buttonStyle(.secondary)
            }
            #endif
        }
        .task(id: pickerItem) { await loadPickedPhoto() }
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraPicker { data in viewModel.setPhoto(data) }
                .ignoresSafeArea()
        }
    }

    private func loadPickedPhoto() async {
        guard let pickerItem else { return }
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }
        do {
            if let data = try await pickerItem.loadTransferable(type: Data.self) {
                viewModel.setPhoto(data)
            }
        } catch {
            Logger.app.error("Loading the picked photo failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

private struct PhotoPreview: View {
    let photoData: Data?
    let hasUploadedPhoto: Bool
    let isLoading: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.lg).fill(Color.brandSoft)
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .accessibilityLabel(Text("Selected photo"))
            } else if isLoading {
                ProgressView()
            } else {
                Label(hasUploadedPhoto ? "Current photo kept" : "No photo yet", systemImage: hasUploadedPhoto ? "checkmark.circle" : "camera")
                    .font(.passdownHeadline)
                    .foregroundStyle(Color.brand)
            }
        }
        .aspectRatio(Size.photoPreviewAspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
    }
}
