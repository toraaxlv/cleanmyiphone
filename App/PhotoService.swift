import AVKit
import Foundation
import Photos
import UIKit

/// Jembatan ke Photos iPhone. Semua kerja berat di background queue.
@MainActor
final class PhotoService: ObservableObject {
    enum AuthState {
        case notDetermined, denied, limited, authorized
    }

    @Published private(set) var authState: AuthState = .notDetermined
    @Published private(set) var items: [MediaItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var loadedCount = 0
    @Published private(set) var lastError: String?

    private let imageManager = PHImageManager.default()

    // MARK: - Cache derived data, dihitung sekali per scan dan diganti total tiap scan selesai.
    // Ukurannya terbatas oleh isi library itu sendiri karena semua entri diganti, bukan ditambah terus.
    private var cachedDayGroups: [DayGroup]?
    private var cachedSortedGroups: [DaySortMode: [DayGroup]] = [:]
    private var cachedDuplicateGroups: [SimilarGroup]?
    private var cachedBurstGroups: [SimilarGroup]?
    private var cachedLargestItems: [MediaItem]?
    private var cachedLargestVideos: [MediaItem]?
    private var cachedScreenshotItems: [MediaItem]?
    private var reclaimableCache: (settings: ProtectionSettings, bytes: Int64)?
    private var cachedTotals: LibraryTotals?

    struct LibraryTotals {
        let totalBytes: Int64
        let photoBytes: Int64
        let videoBytes: Int64
        let photoCount: Int
        let videoCount: Int
    }

    private let thumbnailCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        cache.totalCostLimit = 60_000_000
        return cache
    }()

    var dayGroups: [DayGroup] {
        if let cachedDayGroups { return cachedDayGroups }
        let groups = DaySorter.groupByDay(items)
        cachedDayGroups = groups
        return groups
    }

    func sortedDayGroups(mode: DaySortMode) -> [DayGroup] {
        if let cached = cachedSortedGroups[mode] { return cached }
        let sorted = DaySorter.sort(dayGroups, mode: mode)
        cachedSortedGroups[mode] = sorted
        return sorted
    }

    var duplicateGroups: [SimilarGroup] {
        if let cachedDuplicateGroups { return cachedDuplicateGroups }
        let groups = SimilarDetector.likelyDuplicates(items)
        cachedDuplicateGroups = groups
        return groups
    }

    var burstGroups: [SimilarGroup] {
        if let cachedBurstGroups { return cachedBurstGroups }
        let groups = SimilarDetector.bursts(items)
        cachedBurstGroups = groups
        return groups
    }

    var largestItems: [MediaItem] {
        if let cachedLargestItems { return cachedLargestItems }
        let result = Array(items.sorted { $0.byteSize > $1.byteSize }.prefix(50))
        cachedLargestItems = result
        return result
    }

    var largestVideos: [MediaItem] {
        if let cachedLargestVideos { return cachedLargestVideos }
        let result = items.filter(\.isVideo).sorted { $0.byteSize > $1.byteSize }
        cachedLargestVideos = result
        return result
    }

    var screenshotItems: [MediaItem] {
        if let cachedScreenshotItems { return cachedScreenshotItems }
        let result = items.filter(\.isScreenshot).sorted { $0.byteSize > $1.byteSize }
        cachedScreenshotItems = result
        return result
    }

    var totals: LibraryTotals {
        if let cachedTotals { return cachedTotals }
        var photoBytes: Int64 = 0
        var videoBytes: Int64 = 0
        var photoCount = 0
        var videoCount = 0
        for item in items {
            if item.isVideo {
                videoBytes += item.byteSize
                videoCount += 1
            } else {
                photoBytes += item.byteSize
                photoCount += 1
            }
        }
        let result = LibraryTotals(totalBytes: photoBytes + videoBytes,
                                   photoBytes: photoBytes,
                                   videoBytes: videoBytes,
                                   photoCount: photoCount,
                                   videoCount: videoCount)
        cachedTotals = result
        return result
    }

    func reclaimableBytes(settings: ProtectionSettings) -> Int64 {
        if let reclaimableCache, reclaimableCache.settings == settings {
            return reclaimableCache.bytes
        }
        let now = Date()
        let bytes = dayGroups.reduce(0) {
            $0 + $1.reclaimableBytes(protectFavorites: settings.protectFavorites,
                                     filter: settings.mediaFilter,
                                     protectYoungerThan: settings.protectRecentDays,
                                     now: now)
        }
        reclaimableCache = (settings, bytes)
        return bytes
    }

    private func invalidateDerivedCaches() {
        cachedDayGroups = nil
        cachedSortedGroups.removeAll()
        cachedDuplicateGroups = nil
        cachedBurstGroups = nil
        cachedLargestItems = nil
        cachedLargestVideos = nil
        cachedScreenshotItems = nil
        reclaimableCache = nil
        cachedTotals = nil
        thumbnailCache.removeAllObjects()
    }

    init() {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized:
            authState = .authorized
            Task { await loadAll() }
        case .limited:
            authState = .limited
            Task { await loadAll() }
        case .denied, .restricted:
            authState = .denied
        case .notDetermined:
            authState = .notDetermined
        @unknown default:
            authState = .denied
        }
    }

    func requestAccessAndLoad() {
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            switch status {
            case .authorized:
                authState = .authorized
                await loadAll()
            case .limited:
                authState = .limited
                await loadAll()
            case .denied, .restricted:
                authState = .denied
            case .notDetermined:
                authState = .notDetermined
            @unknown default:
                authState = .denied
            }
        }
    }

    func loadAll() async {
        guard !isLoading else { return }
        isLoading = true
        loadedCount = 0
        lastError = nil

        let fetched: [MediaItem] = await Task.detached(priority: .userInitiated) { [imageManager] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                            PHAssetMediaType.image.rawValue,
                                            PHAssetMediaType.video.rawValue)
            let result = PHAsset.fetchAssets(with: options)
            var collected: [MediaItem] = []
            collected.reserveCapacity(result.count)
            result.enumerateObjects { asset, _, _ in
                if let item = Self.makeItem(from: asset, manager: imageManager) {
                    collected.append(item)
                }
            }
            return collected
        }.value

        items = fetched
        invalidateDerivedCaches()
        loadedCount = fetched.count
        isLoading = false
    }

    nonisolated static func makeItem(from asset: PHAsset, manager: PHImageManager) -> MediaItem? {
        guard let created = asset.creationDate else { return nil }
        let isVideo = asset.mediaType == .video

        var photoSize: Int64?
        var fullSizePhotoSize: Int64?
        var videoSize: Int64?
        var fullSizeVideoSize: Int64?
        var pairedVideoSize: Int64?
        var fullSizePairedVideoSize: Int64?
        for resource in PHAssetResource.assetResources(for: asset) {
            guard let size = resource.value(forKey: "fileSize") as? NSNumber else { continue }
            switch resource.type {
            case .photo:
                if photoSize == nil { photoSize = size.int64Value }
            case .fullSizePhoto:
                if fullSizePhotoSize == nil { fullSizePhotoSize = size.int64Value }
            case .video:
                if videoSize == nil { videoSize = size.int64Value }
            case .fullSizeVideo:
                if fullSizeVideoSize == nil { fullSizeVideoSize = size.int64Value }
            case .pairedVideo:
                if pairedVideoSize == nil { pairedVideoSize = size.int64Value }
            case .fullSizePairedVideo:
                if fullSizePairedVideoSize == nil { fullSizePairedVideoSize = size.int64Value }
            default:
                break
            }
        }

        let exactTotal = isVideo
            ? ResourceTotals.combined(videoSize, fullSizeVideoSize)
            : ResourceTotals.livePhoto(photo: photoSize,
                                         fullSizePhoto: fullSizePhotoSize,
                                         pairedVideo: pairedVideoSize,
                                         fullSizePairedVideo: fullSizePairedVideoSize)
        let exactBytes: Int64? = exactTotal > 0 ? exactTotal : nil

        let estimated: Int64
        if isVideo {
            let pixels = Double(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1))
            let bytesPerPixelSecond: Double = asset.pixelWidth >= 3840 ? 0.55 : 0.28
            estimated = Int64(pixels * max(asset.duration, 0) * bytesPerPixelSecond)
        } else {
            var value = Double(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1)) * 0.18
            if asset.mediaSubtypes.contains(.photoLive) {
                value += Double(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1)) * 0.35
            }
            estimated = Int64(value)
        }

        return MediaItem(
            id: asset.localIdentifier,
            date: created,
            byteSize: exactBytes ?? estimated,
            sizeIsExact: exactBytes != nil,
            isVideo: isVideo,
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
            isLivePhoto: asset.mediaSubtypes.contains(.photoLive),
            isFavorite: asset.isFavorite,
            duration: asset.duration,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight
        )
    }

    func thumbnail(for itemID: String, size: CGFloat = 180) async -> UIImage? {
        let cacheKey = "\(itemID)-thumb-\(Int(size))" as NSString
        if let cached = thumbnailCache.object(forKey: cacheKey) {
            return cached
        }

        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier == %@", itemID)
        options.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: options).firstObject else { return nil }

        let requestOptions = PHImageRequestOptions()
        requestOptions.deliveryMode = .fastFormat
        requestOptions.resizeMode = .fast
        requestOptions.isSynchronous = false

        let result: UIImage? = await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            imageManager.requestImage(for: asset,
                                      targetSize: CGSize(width: size, height: size),
                                      contentMode: .aspectFill,
                                      options: requestOptions) { image, _ in
                continuation.resume(returning: image)
            }
        }
        if let result {
            thumbnailCache.setObject(result, forKey: cacheKey, cost: Self.imageCost(result))
        }
        return result
    }

    /// Gambar besar buat preview tahan lama. Ukuran dibatasi 1600px di sisi terpanjang.
    func previewImage(for itemID: String) async -> UIImage? {
        let cacheKey = "\(itemID)-preview" as NSString
        if let cached = thumbnailCache.object(forKey: cacheKey) {
            return cached
        }

        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier == %@", itemID)
        options.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: options).firstObject else { return nil }

        let longest = max(asset.pixelWidth, asset.pixelHeight)
        let scale = longest > 1600 ? 1600 / Double(longest) : 1.0
        let target = CGSize(width: max(1, Double(asset.pixelWidth) * scale),
                            height: max(1, Double(asset.pixelHeight) * scale))

        let requestOptions = PHImageRequestOptions()
        requestOptions.deliveryMode = .highQualityFormat
        requestOptions.resizeMode = .fast
        requestOptions.isSynchronous = false
        requestOptions.isNetworkAccessAllowed = true

        let result: UIImage? = await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            imageManager.requestImage(for: asset,
                                      targetSize: target,
                                      contentMode: .aspectFit,
                                      options: requestOptions) { image, _ in
                continuation.resume(returning: image)
            }
        }
        if let result {
            thumbnailCache.setObject(result, forKey: cacheKey, cost: Self.imageCost(result))
        }
        return result
    }

    private static func imageCost(_ image: UIImage) -> Int {
        Int(max(image.size.width, 1) * max(image.size.height, 1) * 4)
    }

    /// URL file video buat preview. Mengembalikan nil kalau asset bukan video atau file tidak tersedia lokal.
    func videoURL(for itemID: String) async -> URL? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier == %@", itemID)
        options.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: options).firstObject, asset.mediaType == .video else { return nil }

        let requestOptions = PHVideoRequestOptions()
        requestOptions.isNetworkAccessAllowed = true

        return await withCheckedContinuation { (continuation: CheckedContinuation<URL?, Never>) in
            imageManager.requestAVAsset(forVideo: asset, options: requestOptions) { avAsset, _, _ in
                continuation.resume(returning: (avAsset as? AVURLAsset)?.url)
            }
        }
    }

    /// Hapus permanen dari library. iOS akan munculkan dialog konfirmasi sistemnya sendiri,
    /// dan item masuk Recently Deleted dulu (tetap makan storage sampai dikosongkan manual).
    func delete(ids: Set<String>) async -> Bool {
        guard !ids.isEmpty else { return false }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier IN %@", Array(ids))
        let assets = PHAsset.fetchAssets(with: options)
        guard assets.count > 0 else { return false }

        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets)
            }, completionHandler: { success, error in
                if let error {
                    Task { @MainActor in self.lastError = error.localizedDescription }
                }
                continuation.resume(returning: success)
            })
        }
    }
}
