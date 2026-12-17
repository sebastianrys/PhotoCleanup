import Photos
import SwiftUI

/// Loads and shows one photo from the library.
///
/// `.fit` shows the whole photo over a blurred copy of itself (used on cards);
/// `.fill` crops to the frame (used for thumbnails).
struct AssetImageView: View {
    let asset: PHAsset
    var targetSize: CGSize = ImageLoading.cardSize
    var contentMode: ContentMode = .fit

    @Environment(PhotoLibrary.self) private var library
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        Color(.secondarySystemBackground)
            .overlay {
                if let image {
                    // Scaled to fill, this spills past the frame for tall or wide
                    // photos. clipped() hides the spill but doesn't stop it taking
                    // touches, so it's made untouchable (it once covered the header
                    // buttons whenever a screenshot was on top).
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: contentMode == .fit ? 30 : 0)
                        .opacity(contentMode == .fit ? 0.7 : 1)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if let image, contentMode == .fit {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            }
            .overlay {
                if image == nil { ProgressView() }
            }
            .clipped()
            .contentShape(Rectangle()) // touches only inside the frame
            .onAppear(perform: load)
            .onDisappear(perform: cancel)
    }

    private func load() {
        guard image == nil, requestID == nil else { return }
        requestID = library.imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: contentMode == .fit ? .aspectFit : .aspectFill,
            options: ImageLoading.options()
        ) { result, _ in
            guard let result else { return }
            // Called once with a quick low-res image, then again with the sharp one.
            DispatchQueue.main.async { image = result }
        }
    }

    private func cancel() {
        if let requestID { library.imageManager.cancelImageRequest(requestID) }
        requestID = nil
    }
}
