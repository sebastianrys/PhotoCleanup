import AVFoundation
import Photos
import SwiftUI

/// Shows a library video on a card. While the card is on top it plays on a
/// loop so you can tell what the video is; cards underneath show a still frame.
struct VideoPreview: View {
    let asset: PHAsset
    /// Only the top card plays; the rest stay paused to save battery and data.
    let isActive: Bool
    let isMuted: Bool
    let isPaused: Bool

    @Environment(PhotoLibrary.self) private var library
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?
    @State private var isLoading = false

    var body: some View {
        // The still frame (with its blurred backdrop) stays underneath, so the
        // card never goes blank while the video loads or downloads from iCloud.
        AssetImageView(asset: asset)
            .overlay {
                if let player {
                    PlayerLayerView(player: player)
                }
            }
            .overlay {
                if isPaused {
                    Image(systemName: "play.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white)
                        .padding(26)
                        .background(.ultraThinMaterial, in: Circle())
                        .transition(.scale.combined(with: .opacity))
                } else if isActive && isLoading {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                        .padding(20)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .animation(.easeOut(duration: 0.15), value: isPaused)
            .task(id: isActive) {
                guard isActive else {
                    player?.pause()
                    return
                }
                if player == nil { await load() }
                updatePlayback()
            }
            .onChange(of: isPaused) { updatePlayback() }
            .onChange(of: isMuted) { updatePlayback() }
            .onDisappear { player?.pause() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }

        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true // videos stored in iCloud
        options.deliveryMode = .automatic
        let item: AVPlayerItem? = await withCheckedContinuation { continuation in
            library.imageManager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.resume(returning: item)
            }
        }
        guard let item, !Task.isCancelled else { return }

        let queue = AVQueuePlayer()
        looper = AVPlayerLooper(player: queue, templateItem: item)
        player = queue
    }

    private func updatePlayback() {
        guard let player else { return }
        player.isMuted = isMuted
        if isActive && !isPaused {
            Self.configureAudio(muted: isMuted)
            player.play()
        } else {
            player.pause()
        }
    }

    /// Muted previews mix with whatever else is playing (music, podcasts).
    /// With sound on, the video takes over audio and plays even in silent mode.
    private static func configureAudio(muted: Bool) {
        let session = AVAudioSession.sharedInstance()
        if muted {
            try? session.setCategory(.ambient)
        } else {
            try? session.setCategory(.playback, mode: .moviePlayback)
        }
        try? session.setActive(true)
    }
}

/// A bare video surface with no playback controls, so swipes still reach the card.
private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
