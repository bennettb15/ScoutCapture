import Combine
import Foundation
import UIKit

private let isAssetImageCacheLoggingEnabled = false

@inline(__always)
private func verboseLog(_ message: @autoclosure () -> String) {
    guard isAssetImageCacheLoggingEnabled else { return }
    print(message())
}

// MARK: - Asset Image Cache

final class AssetImageCache: ObservableObject {
    private let cache = NSCache<NSString, UIImage>()
    private let decoder: any ReportAssetImageDecoding
    private let thumbnailQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "ScoutCapture.AssetImageCache.Thumbnails"
        queue.qualityOfService = .utility
        queue.maxConcurrentOperationCount = 2
        return queue
    }()
    private let stateQueue = DispatchQueue(label: "ScoutCapture.AssetImageCache.State")
    private var inflightThumbnailCompletions: [NSString: [(UIImage?) -> Void]] = [:]

    init(decoder: any ReportAssetImageDecoding = LocalReportAssetImageDecoder()) {
        self.decoder = decoder
        cache.countLimit = 120
    }

    private func makeThumbnail(from asset: ReportAsset, pixelSize: CGFloat) -> UIImage? {
        decoder.thumbnail(at: asset.fileURL, pixelSize: pixelSize)
    }

    func requestThumbnail(for asset: ReportAsset, pixelSize: CGFloat, completion: @escaping (UIImage?) -> Void) {
        let key = "\(asset.localIdentifier)-\(Int(pixelSize))" as NSString
        if let cached = cache.object(forKey: key) {
            verboseLog("[GalleryImage] mode=thumb cache=hit id=\(asset.localIdentifier) px=\(Int(pixelSize))")
            completion(cached)
            return
        }
        verboseLog("[GalleryImage] mode=thumb cache=miss id=\(asset.localIdentifier) px=\(Int(pixelSize))")
        let shouldStartDecode: Bool = stateQueue.sync {
            if inflightThumbnailCompletions[key] != nil {
                inflightThumbnailCompletions[key, default: []].append(completion)
                return false
            }
            inflightThumbnailCompletions[key] = [completion]
            return true
        }
        guard shouldStartDecode else { return }

        thumbnailQueue.addOperation { [weak self] in
            guard let self else { return }
            let thumb = self.makeThumbnail(from: asset, pixelSize: pixelSize)
            if let thumb {
                self.cache.setObject(thumb, forKey: key)
            }
            let completions = self.stateQueue.sync { () -> [(UIImage?) -> Void] in
                let callbacks = self.inflightThumbnailCompletions.removeValue(forKey: key) ?? []
                return callbacks
            }
            DispatchQueue.main.async {
                for callback in completions {
                    callback(thumb)
                }
            }
        }
    }

    func cachedThumbnail(for asset: ReportAsset, pixelSize: CGFloat) -> UIImage? {
        let key = "\(asset.localIdentifier)-\(Int(pixelSize))" as NSString
        return cache.object(forKey: key)
    }

    func requestFull(for asset: ReportAsset, completion: @escaping (UIImage?) -> Void) {

        let key = "\(asset.localIdentifier)-full" as NSString
        if let cached = cache.object(forKey: key) {
            verboseLog("[GalleryImage] mode=full cache=hit id=\(asset.localIdentifier)")
            completion(cached)
            return
        }
        verboseLog("[GalleryImage] mode=full cache=miss id=\(asset.localIdentifier)")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let image = self?.decoder.fullImage(at: asset.fileURL) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            self?.cache.setObject(image, forKey: key)
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }

    func invalidate(localIdentifier: String) {
        let trimmed = localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let fullKey = "\(trimmed)-full" as NSString
        cache.removeObject(forKey: fullKey)
    }

    func clearAll() {
        cache.removeAllObjects()
    }
}

