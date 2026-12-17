import Photos
import SwiftUI

/// One photo card. `offset` is how far it's being dragged, which drives the
/// KEEP / DELETE stamps and the colored tint.
struct PhotoCard: View {
    let asset: PHAsset
    var offset: CGSize = .zero
    var threshold: CGFloat = 120
    /// The card on top of the stack; only it plays video.
    var isTop = false

    @Environment(PhotoLibrary.self) private var library
    @AppStorage("videoMuted") private var isMuted = true
    @State private var size: Int64?
    @State private var isPaused = false

    private var isVideo: Bool { asset.mediaType == .video }
    private var progress: CGFloat { max(-1, min(1, offset.width / threshold)) }
    private let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        media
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
            .contentShape(shape)
            .onTapGesture {
                if isVideo && isTop { isPaused.toggle() }
            }
            .task(id: asset.localIdentifier) {
                size = await library.fileSize(of: asset)
            }
    }

    @ViewBuilder
    private var media: some View {
        if isVideo {
            VideoPreview(asset: asset, isActive: isTop, isMuted: isMuted, isPaused: isPaused)
        } else {
            AssetImageView(asset: asset)
        }
    }

    private var details: some View {
        HStack(alignment: .bottom) {
            labels
            Spacer(minLength: 0)
            if isVideo && isTop {
                Button {
                    isMuted.toggle()
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isMuted ? "Turn Sound On" : "Turn Sound Off")
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .padding(.top, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        )
    }

    private var labels: some View {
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
