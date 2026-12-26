import AVFoundation
import SwiftUI

/// Une photo ou vidéo entière, avec sa date. La vidéo se lance seule quand la carte est active.
struct MediaCard: View {
    let item: MediaItem
    let pixelSize: CGSize
    let isActive: Bool
    @Binding var soundOn: Bool

    var body: some View {
        let asset = MediaLoader.shared.asset(item.id)
        ZStack {
            Theme.card
            AssetImage(id: item.id, pixelSize: pixelSize, showsStatus: isActive && !item.isVideo)
            if item.isVideo && isActive {
                VideoSurface(id: item.id, soundOn: soundOn)
            }
        }
        .overlay(alignment: .bottom) {
            HStack {
                HStack(spacing: 6) {
                    Text(Self.dateText(asset?.creationDate))
                    if asset?.isFavorite == true { Image(systemName: "heart.fill") }
                }
                .modifier(Caption())
                Spacer(minLength: 8)
                if item.isVideo {
                    HStack(spacing: 6) {
                        Text(Wording.duration(asset?.duration ?? 0)).monospacedDigit()
                        Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }
                    .modifier(Caption())
                }
            }
            .padding(12)
        }
        .clipShape(.rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24))
        .onTapGesture { if item.isVideo { soundOn.toggle() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.isVideo ? "Vidéo" : "Photo"), \(Self.dateText(asset?.creationDate))")
        .accessibilityHint(item.isVideo ? "Toucher pour activer ou couper le son" : "")
        .accessibilityAddTraits(.isImage)
    }

    private static func dateText(_ date: Date?) -> String {
        guard let date else { return "Sans date" }
        return date.formatted(.dateTime.day().month(.wide).year().locale(Wording.locale))
    }
}

/// Pastille lisible sur n'importe quelle photo.
private struct Caption: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.black.opacity(0.6), in: .capsule)
    }
}

/// Lecture en boucle, sans commandes à l'écran pour ne pas gêner le balayage.
private struct VideoSurface: View {
    let id: String
    let soundOn: Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var player = AVPlayer()
    @State private var progress: Double?
    @State private var isReady = false
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        PlayerLayerView(player: player)
            .overlay {
                if failed {
                    VStack(spacing: 12) {
                        Label("Vidéo indisponible", systemImage: "icloud.slash")
                            .font(.subheadline.weight(.semibold))
                        Button("Réessayer") {
                            failed = false
                            attempt += 1
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(16)
                    .background(.regularMaterial, in: .rect(cornerRadius: 16))
                } else if let progress, progress < 1, !isReady {
                    CloudProgress(progress: progress)
                } else if !isReady {
                    ProgressView()
                }
            }
            .task(id: attempt) { await play() }
            .onChange(of: soundOn, initial: true) { applySound() }
            .onChange(of: scenePhase) { if scenePhase == .active, isReady { player.play() } }
            .onDisappear {
                player.pause()
                player.replaceCurrentItem(with: nil)
            }
    }

    private func play() async {
        guard let asset = MediaLoader.shared.asset(id) else {
            failed = true
            return
        }
        var loaded: AVPlayerItem?
        for await update in MediaLoader.shared.video(asset) {
            switch update {
            case .value(let item): loaded = item
            case .progress(let value): progress = value
            case .failed: failed = !Task.isCancelled
            }
        }
        guard let loaded, !Task.isCancelled else { return }
        player.actionAtItemEnd = .none
        player.replaceCurrentItem(with: loaded)
        isReady = true
        player.play()
        let ends = NotificationCenter.default.notifications(
            named: AVPlayerItem.didPlayToEndTimeNotification, object: loaded)
        for await _ in ends {
            _ = await player.seek(to: .zero)
            player.play()
        }
    }

    /// Sans le son, on n'interrompt pas la musique en cours.
    private func applySound() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(soundOn ? .playback : .ambient)
        player.isMuted = !soundOn
    }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    final class View: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> View {
        let view = View()
        view.isUserInteractionEnabled = false
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: View, context: Context) {
        view.playerLayer.player = player
    }
}
