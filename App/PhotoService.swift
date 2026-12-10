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
        loadedCount = fetched.count
        isLoading = false
    }

    nonisolated static func makeItem(from asset: PHAsset, manager: PHImageManager) -> MediaItem? {
        guard let created = asset.creationDate else { return nil }
        let isVideo = asset.mediaType == .video

        var exactBytes: Int64?
        for resource in PHAssetResource.assetResources(for: asset) {
            if resource.type == .photo || resource.type == .video || resource.type == .alternatePhoto {
                if let size = resource.value(forKey: "fileSize") as? NSNumber {
                    exactBytes = size.int64Value
                    break
                }
            }
        }

        let estimated: Int64
        if isVideo {
            let pixels = Double(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1))
            let bytesPerPixelSecond: Double = asset.pixelWidth >= 3840 ? 0.55 : 0.28
            estimated = Int64(pixels * max(asset.duration, 0) * bytesPerPixelSecond)
        } else {
            estimated = Int64(Double(max(asset.pixelWidth, 1) * max(asset.pixelHeight, 1)) * 0.18)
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
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier == %@", itemID)
        options.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: options).firstObject else { return nil }

        let requestOptions = PHImageRequestOptions()
        requestOptions.deliveryMode = .fastFormat
        requestOptions.resizeMode = .fast
        requestOptions.isSynchronous = false

        return await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            imageManager.requestImage(for: asset,
                                      targetSize: CGSize(width: size, height: size),
                                      contentMode: .aspectFill,
                                      options: requestOptions) { image, _ in
                continuation.resume(returning: image)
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
