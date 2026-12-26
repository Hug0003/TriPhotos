import AVFoundation
import Photos
import SwiftUI

/// Une étape du chargement : aperçu, progression iCloud, version finale ou échec.
enum LoadUpdate<Value> {
    case value(Value)
    case progress(Double)
    case failed
}

/// Demande à PhotoKit les images et vidéos, y compris celles restées sur iCloud.
/// Arrêter d'écouter le flux annule la demande.
final class MediaLoader {
    static let shared = MediaLoader()

    private let manager = PHCachingImageManager()
    private let assets = NSCache<NSString, PHAsset>()
    private var prepared: (ids: Set<String>, size: CGSize) = ([], .zero)

    func asset(_ id: String) -> PHAsset? {
        if let known = assets.object(forKey: id as NSString) { return known }
        let found = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
        if let found { assets.setObject(found, forKey: id as NSString) }
        return found
    }

    func image(_ asset: PHAsset, size: CGSize, mode: PHImageContentMode) -> AsyncStream<LoadUpdate<UIImage>> {
        AsyncStream { continuation in
            let options = Self.imageOptions()
            options.progressHandler = { progress, _, _, _ in
                continuation.yield(.progress(progress))
            }
            let request = manager.requestImage(
                for: asset, targetSize: size, contentMode: mode, options: options
            ) { image, info in
                if let image { continuation.yield(.value(image)) }
                let isPreview = info?[PHImageResultIsDegradedKey] as? Bool ?? false
                guard !isPreview else { return }
                if image == nil { continuation.yield(.failed) }
                continuation.finish()
            }
            continuation.onTermination = { [manager] _ in manager.cancelImageRequest(request) }
        }
    }

    func video(_ asset: PHAsset) -> AsyncStream<LoadUpdate<AVPlayerItem>> {
        AsyncStream { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .automatic
            options.progressHandler = { progress, _, _, _ in
                continuation.yield(.progress(progress))
            }
            let request = manager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.yield(item.map { .value($0) } ?? .failed)
                continuation.finish()
            }
            continuation.onTermination = { [manager] _ in manager.cancelImageRequest(request) }
        }
    }

    /// Prépare les prochaines cartes et libère celles qui sont passées.
    @MainActor
    func prepare(_ ids: [String], size: CGSize) {
        guard size.width > 0 else { return }
        let wanted = Set(ids)
        if prepared.size != size {
            manager.stopCachingImagesForAllAssets()
            prepared = ([], size)
        }
        let old = prepared.ids.subtracting(wanted).compactMap(asset)
        let new = wanted.subtracting(prepared.ids).compactMap(asset)
        manager.stopCachingImages(for: old, targetSize: size, contentMode: .aspectFit, options: Self.imageOptions())
        manager.startCachingImages(for: new, targetSize: size, contentMode: .aspectFit, options: Self.imageOptions())
        prepared.ids = wanted
    }

    private static func imageOptions() -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return options
    }
}

/// Affiche une photo (ou l'image d'une vidéo), d'abord en aperçu puis nette.
struct AssetImage: View {
    let id: String
    let pixelSize: CGSize
    var mode: ContentMode = .fit
    /// Montre la progression iCloud et l'erreur hors ligne. Inutile sur une vignette.
    var showsStatus = false

    @State private var image: UIImage?
    @State private var progress: Double?
    @State private var failed = false
    @State private var attempt = 0

    private struct Request: Equatable {
        let id: String
        let size: CGSize
        let attempt: Int
    }

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: mode)
                }
            }
            .clipped()
            .overlay {
                if showsStatus { status }
            }
            .task(id: Request(id: id, size: pixelSize, attempt: attempt)) { await load() }
    }

    @ViewBuilder private var status: some View {
        if failed {
            VStack(spacing: 12) {
                Label(
                    image == nil ? "Image indisponible" : "Aperçu seulement",
                    systemImage: "icloud.slash")
                    .font(.subheadline.weight(.semibold))
                Button("Réessayer") {
                    failed = false
                    attempt += 1
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(16)
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
        } else if let progress, progress < 1 {
            CloudProgress(progress: progress)
        } else if image == nil {
            ProgressView()
        }
    }

    private func load() async {
        guard pixelSize.width > 0 else { return }
        guard let asset = MediaLoader.shared.asset(id) else {
            failed = true
            return
        }
        let photoMode: PHImageContentMode = mode == .fit ? .aspectFit : .aspectFill
        for await update in MediaLoader.shared.image(asset, size: pixelSize, mode: photoMode) {
            switch update {
            case .value(let new): image = new
            case .progress(let value): progress = value
            case .failed: failed = !Task.isCancelled
            }
        }
        progress = nil
    }
}

struct CloudProgress: View {
    let progress: Double

    var body: some View {
        Label("iCloud \(Int(progress * 100)) %", systemImage: "icloud.and.arrow.down")
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
    }
}
