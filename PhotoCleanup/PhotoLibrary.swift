import Observation
import Photos
import UIKit

/// Shared image request settings, so prefetching and display hit the same cache.
enum ImageLoading {
    static let cardSize = CGSize(width: 1200, height: 1200)
    static let thumbnailSize = CGSize(width: 300, height: 300)

    static func options() -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true // photos stored in iCloud
        return options
    }
}

/// Holds the queue of photos to review and the decisions made so far.
///
/// Nothing is deleted while swiping: photos swiped left are only *marked*.
/// They are removed in one batch from `deleteMarked()`, which shows the
/// system's own confirmation, and they land in "Recently Deleted" for 30 days.
@MainActor
@Observable
final class PhotoLibrary {
    enum Access { case notDetermined, granted, limited, denied }

    struct Decision {
        let asset: PHAsset
        var keep: Bool
    }

    private(set) var access: Access
    private(set) var assets: [PHAsset] = []
    private(set) var index = 0
    private(set) var markedForDeletion: [PHAsset] = []
    private(set) var history: [Decision] = []
    private(set) var deletedTotal: Int

    let imageManager = PHCachingImageManager()

    @ObservationIgnored private var keptIDs: Set<String>
    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Keys {
        static let kept = "keptAssetIDs"
        static let deletedTotal = "deletedTotal"
    }

    init() {
        keptIDs = Set(defaults.stringArray(forKey: Keys.kept) ?? [])
        deletedTotal = defaults.integer(forKey: Keys.deletedTotal)
        access = Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    // MARK: - Reading state

    var hasAccess: Bool { access == .granted || access == .limited }
    var current: PHAsset? { index < assets.count ? assets[index] : nil }
    var remaining: Int { max(assets.count - index, 0) }
    var canUndo: Bool { !history.isEmpty }

    func upcoming(_ count: Int) -> [PHAsset] {
        guard index < assets.count else { return [] }
        return Array(assets[index..<min(index + count, assets.count)])
    }

    // MARK: - Access

    /// Asks for access if needed, then loads the library.
    func start() async {
        if access == .notDetermined {
            access = Self.map(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
        }
        if hasAccess { reload() }
    }

    /// Picks up changes made in Settings while the app was in the background.
    func refreshAccess() {
        let latest = Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        guard latest != access else { return }
        access = latest
        if hasAccess { reload() }
    }

    private static func map(_ status: PHAuthorizationStatus) -> Access {
        switch status {
        case .authorized: .granted
        case .limited: .limited
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    // MARK: - Loading

    /// Fetches every photo, newest first, skipping ones already kept or marked.
    func reload() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: .image, options: options)
        let all = result.count > 0 ? result.objects(at: IndexSet(integersIn: 0..<result.count)) : []

        let skip = keptIDs.union(markedForDeletion.map(\.localIdentifier))
        assets = all.filter { !skip.contains($0.localIdentifier) }
        index = 0
        history = []
        prefetch()
    }

    private func prefetch() {
        imageManager.startCachingImages(
            for: upcoming(4),
            targetSize: ImageLoading.cardSize,
            contentMode: .aspectFit,
            options: ImageLoading.options()
        )
    }

    // MARK: - Decisions

    func decide(keep: Bool) {
        guard let asset = current else { return }
        if keep {
            keptIDs.insert(asset.localIdentifier)
            saveKept()
        } else {
            markedForDeletion.append(asset)
        }
        history.append(Decision(asset: asset, keep: keep))
        index += 1

        imageManager.stopCachingImages(
            for: [asset],
            targetSize: ImageLoading.cardSize,
            contentMode: .aspectFit,
            options: ImageLoading.options()
        )
        prefetch()
    }

    func undo() {
        guard let last = history.popLast() else { return }
        if last.keep {
            keptIDs.remove(last.asset.localIdentifier)
            saveKept()
        } else {
            markedForDeletion.removeAll { $0.localIdentifier == last.asset.localIdentifier }
        }
        index -= 1
    }

    /// Takes a photo off the delete list and keeps it instead.
    func rescue(_ asset: PHAsset) {
        let id = asset.localIdentifier
        markedForDeletion.removeAll { $0.localIdentifier == id }
        keptIDs.insert(id)
        saveKept()
        if let i = history.lastIndex(where: { $0.asset.localIdentifier == id }) {
            history[i].keep = true
        }
    }

    /// Deletes every marked photo in one request. iOS asks the user to confirm;
    /// if they cancel this throws and the photos stay marked.
    func deleteMarked() async throws {
        let ids = markedForDeletion.map(\.localIdentifier)
        guard !ids.isEmpty else { return }

        try await PHPhotoLibrary.shared().performChanges {
            let toDelete = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            PHAssetChangeRequest.deleteAssets(toDelete)
        }

        deletedTotal += ids.count
        defaults.set(deletedTotal, forKey: Keys.deletedTotal)
        markedForDeletion = []
        history = [] // deleted photos can't be swiped back
    }

    /// Puts every previously kept photo back in the queue.
    func forgetKept() {
        keptIDs = []
        saveKept()
        reload()
    }

    private func saveKept() {
        defaults.set(Array(keptIDs), forKey: Keys.kept)
    }
}
