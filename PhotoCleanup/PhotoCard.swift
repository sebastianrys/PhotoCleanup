import Photos
import SwiftUI

/// One photo card. `offset` is how far it's being dragged, which drives the
/// KEEP / DELETE stamps and the colored tint.
struct PhotoCard: View {
    let asset: PHAsset
    var offset: CGSize = .zero
    var threshold: CGFloat = 120

    @Environment(PhotoLibrary.self) private var library
    @State private var size: Int64?

    private var progress: CGFloat { max(-1, min(1, offset.width / threshold)) }
    private let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        AssetImageView(asset: asset)
            .overlay {
                (progress > 0 ? Color.green : Color.red)
                    .opacity(abs(progress) * 0.25)
            }
            .overlay(alignment: .bottomLeading) { details }
            .overlay(alignment: .topLeading) {
                Stamp(text: "KEEP", color: .green, angle: -14)
                    .opacity(max(progress, 0))
            }
            .overlay(alignment: .topTrailing) {
                Stamp(text: "DELETE", color: .red, angle: 14)
                    .opacity(max(-progress, 0))
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.15), lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            .task(id: asset.localIdentifier) {
                size = await library.fileSize(of: asset)
            }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let date = asset.creationDate {
                Text(date, format: .dateTime.day().month(.wide).year())
                    .font(.headline)
            }
            HStack(spacing: 10) {
                if asset.mediaType == .video {
                    Label(Duration.seconds(asset.duration).formatted(.time(pattern: .minuteSecond)),
                          systemImage: "video.fill")
                }
                if let size {
                    Label(size.formatted(.byteCount(style: .file)), systemImage: "internaldrive")
                }
                if asset.mediaSubtypes.contains(.photoScreenshot) {
                    Label("Screenshot", systemImage: "camera.viewfinder")
                }
                if asset.mediaSubtypes.contains(.photoLive) {
                    Label("Live", systemImage: "livephoto")
                }
                if asset.isFavorite {
                    Label("Favorite", systemImage: "heart.fill")
                }
            }
            .font(.caption.weight(.medium))
            .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(20)
        .padding(.top, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        )
    }
}

private struct Stamp: View {
    let text: String
    let color: Color
    let angle: Double

    var body: some View {
        Text(text)
            .font(.system(size: 38, weight: .heavy, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: 5))
            .background(.black.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
            .rotationEffect(.degrees(angle))
            .padding(28)
    }
}
