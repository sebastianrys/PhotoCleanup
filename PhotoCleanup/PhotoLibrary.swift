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
    private(set) var filter: PhotoFilter
    private(set) var assets: [PHAsset] = []
    private(set) var index = 0
    private(set) var markedForDeletion: [PHAsset] = []
    private(set) var history: [Decision] = []
    private(set) var deletedTotal: Int
    private(set) var bytesFreed: Int64
    /// True while the queue is being built for the current filter.
    private(set) var isLoading = true
    /// 0...1 while measuring file sizes for "Largest first", otherwise nil.
    private(set) var sizingProgress: Double?

    let imageManager = PHCachingImageManager()

    @ObservationIgnored private var keptIDs: Set<String>
    @ObservationIgnored private var sizeCache: [String: Int64] = [:]
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Keys {
        static let kept = "keptAssetIDs"
        static let deletedTotal = "deletedTotal"
        static let bytesFreed = "bytesFreed"
        static let filter = "filter"
    }

    init() {
        keptIDs = Set(defaults.stringArray(forKey: Keys.kept) ?? [])
        deletedTotal = defaults.integer(forKey: Keys.deletedTotal)
        bytesFreed = Int64(defaults.integer(forKey: Keys.bytesFreed))
        filter = defaults.data(forKey: Keys.filter)
            .flatMap { try? JSONDecoder().decode(PhotoFilter.self, from: $0) } ?? PhotoFilter()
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

    // MARK: - Filtering and loading

    func apply(_ newFilter: PhotoFilter) {
        guard newFilter != filter else { return }
        filter = newFilter
        if let data = try? JSONEncoder().encode(newFilter) {
            defaults.set(data, forKey: Keys.filter)
        }
        reload()
    }

    /// Rebuilds the queue for the current filter, skipping photos already kept
    /// or marked. Runs in the background; for "Largest first" it measures every
    /// file, which can take a few seconds on a big library.
    func reload() {
        loadGeneration += 1
        let generation = loadGeneration
        let filter = filter
        let skip = keptIDs.union(markedForDeletion.map(\.localIdentifier))
        let knownSizes = sizeCache
        isLoading = true
        sizingProgress = nil

        Task {
            let found = await Task.detached(priority: .userInitiated) {
                Self.fetchAssets(matching: filter).filter { !skip.contains($0.localIdentifier) }
            }.value
            guard generation == loadGeneration else { return } // a newer filter took over

            var ordered = found
            if filter.order == .largest {
                sizingProgress = 0
                let report: @Sendable (Double) -> Void = { [weak self] progress in
                    Task { @MainActor in
                        guard let self, generation == self.loadGeneration else { return }
                        self.sizingProgress = progress
                    }
                }
                let sizes = await Task.detached(priority: .userInitiated) {
                    Self.measureSizes(of: found, known: knownSizes, progress: report)
                }.value
                guard generation == loadGeneration else { return }
                sizeCache.merge(sizes) { _, new in new }
                ordered.sort { (sizes[$0.localIdentifier] ?? 0) > (sizes[$1.localIdentifier] ?? 0) }
            }

            assets = ordered
            index = 0
            history = []
            isLoading = false
            sizingProgress = nil
            prefetch()
        }
    }

    nonisolated private static func fetchAssets(matching filter: PhotoFilter) -> [PHAsset] {
        let image = PHAssetMediaType.image.rawValue
        let video = PHAssetMediaType.video.rawValue
        var predicates: [NSPredicate] = []

        switch filter.kind {
        case .everything:
            predicates.append(NSPredicate(format: "mediaType == %d || mediaType == %d", image, video))
        case .photos, .selfies:
            predicates.append(NSPredicate(format: "mediaType == %d", image))
        case .videos:
            predicates.append(NSPredicate(format: "mediaType == %d", video))
        case .screenshots:
            predicates.append(NSPredicate(format: "mediaType == %d && (mediaSubtypes & %d) != 0",
                                          image, PHAssetMediaSubtype.photoScreenshot.rawValue))
        case .livePhotos:
            predicates.append(NSPredicate(format: "mediaType == %d && (mediaSubtypes & %d) != 0",
                                          image, PHAssetMediaSubtype.photoLive.rawValue))
        }

        let calendar = Calendar.current
        switch filter.age {
        case .anyTime:
            break
        case .lastMonth:
            let start = calendar.date(byAdding: .day, value: -30, to: .now)!
            predicates.append(NSPredicate(format: "creationDate >= %@", start as NSDate))
        case .lastYear:
            let start = calendar.date(byAdding: .year, value: -1, to: .now)!
            predicates.append(NSPredicate(format: "creationDate >= %@", start as NSDate))
        case .olderThanYear:
            let end = calendar.date(byAdding: .year, value: -1, to: .now)!
            predicates.append(NSPredicate(format: "creationDate < %@", end as NSDate))
        }

        if filter.skipFavorites {
            predicates.append(NSPredicate(format: "favorite == NO"))
        }

        let options = PHFetchOptions()
        options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: filter.order == .oldest)]

        let result: PHFetchResult<PHAsset>
        if filter.kind == .selfies {
            guard let album = PHAssetCollection.fetchAssetCollections(
                with: .smartAlbum, subtype: .smartAlbumSelfPortraits, options: nil
            ).firstObject else { return [] }
            result = PHAsset.fetchAssets(in: album, options: options)
        } else {
            result = PHAsset.fetchAssets(with: options)
        }
        guard result.count > 0 else { return [] }
        return result.objects(at: IndexSet(integersIn: 0..<result.count))
    }

    private func prefetch() {
        imageManager.startCachingImages(
            for: upcoming(4),
            targetSize: ImageLoading.cardSize,
            contentMode: .aspectFit,
            options: ImageLoading.options()
        )
    }

    // MARK: - File sizes

    /// Bytes on disk for one item, counting every stored file (edited and
    /// original versions, and the video half of a Live Photo).
    nonisolated private static func measureSize(of asset: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: asset).reduce(0) { total, resource in
            total + ((resource.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0)
        }
    }

    nonisolated private static func measureSizes(
        of assets: [PHAsset],
        known: [String: Int64],
        progress: @Sendable (Double) -> Void
    ) -> [String: Int64] {
        var sizes = known
        let step = max(assets.count / 50, 1)
        for (i, asset) in assets.enumerated() {
            if sizes[asset.localIdentifier] == nil {
                sizes[asset.localIdentifier] = measureSize(of: asset)
            }
            if i % step == 0 { progress(Double(i) / Double(assets.count)) }
        }
        return sizes
    }

    func fileSize(of asset: PHAsset) async -> Int64 {
        if let known = sizeCache[asset.localIdentifier] { return known }
        let size = await Task.detached(priority: .utility) { Self.measureSize(of: asset) }.value
        sizeCache[asset.localIdentifier] = size
        return size
    }

    func totalSize(of assets: [PHAsset]) async -> Int64 {
        var total: Int64 = 0
        for asset in assets { total += await fileSize(of: asset) }
        return total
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
        let marked = markedForDeletion
        let ids = marked.map(\.localIdentifier)
        guard !ids.isEmpty else { return }
        let bytes = await totalSize(of: marked)

        try await PHPhotoLibrary.shared().performChanges {
            let toDelete = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            PHAssetChangeRequest.deleteAssets(toDelete)
        }

        deletedTotal += ids.count
        bytesFreed += bytes
        defaults.set(deletedTotal, forKey: Keys.deletedTotal)
        defaults.set(bytesFreed, forKey: Keys.bytesFreed)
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
