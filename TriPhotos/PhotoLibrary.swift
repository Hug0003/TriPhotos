import Photos

/// La vraie galerie de l'iPhone.
final class PhotoLibrary: NSObject, MediaLibrary, PHPhotoLibraryChangeObserver {
    @MainActor var onChange: (() -> Void)?
    private var isObserving = false

    func access() -> LibraryAccess {
        let access = Self.convert(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        if access == .full || access == .limited { startObserving() }
        return access
    }

    func requestAccess() async -> LibraryAccess {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return access()
    }

    func loadIndex() async -> [MediaItem] {
        await Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.predicate = NSPredicate(
                format: "mediaType == %d OR mediaType == %d",
                PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
            let assets = PHAsset.fetchAssets(with: options)
            let calendar = Calendar(identifier: .gregorian)
            var items: [MediaItem] = []
            items.reserveCapacity(assets.count)
            assets.enumerateObjects { asset, _, _ in
                items.append(MediaItem(
                    id: asset.localIdentifier,
                    isVideo: asset.mediaType == .video,
                    month: asset.creationDate.map { MonthKey(date: $0, calendar: calendar) }))
            }
            return items
        }.value
    }

    func delete(_ ids: [String]) async throws -> Set<String> {
        var allowed: [PHAsset] = []
        var refused: Set<String> = []
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in
            if asset.canPerform(.delete) {
                allowed.append(asset)
            } else {
                refused.insert(asset.localIdentifier)
            }
        }
        guard !allowed.isEmpty else { return refused }
        let assets = allowed as NSArray
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
        } catch let error as PHPhotosError where error.code == .userCancelled {
            throw CancellationError()
        }
        return refused
    }

    func photoLibraryDidChange(_ change: PHChange) {
        Task { @MainActor in onChange?() }
    }

    /// Observer avant d'avoir l'autorisation la demanderait aussitôt.
    private func startObserving() {
        guard !isObserving else { return }
        isObserving = true
        PHPhotoLibrary.shared().register(self)
    }

    private static func convert(_ status: PHAuthorizationStatus) -> LibraryAccess {
        switch status {
        case .authorized: .full
        case .limited: .limited
        case .notDetermined: .notAsked
        default: .denied
        }
    }
}
