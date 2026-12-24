//
//  CameraStreamProvider.swift
//  SmartYard
//
//  Created by Александр Попов on 08.01.2026.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation
import RxSwift
import SmartYardVideoPlayer

enum CameraStreamTransportPolicy {
    case hlsOnly
    case webRTCPreferred
}

final class CameraStreamProvider: PlayerResourceProviding {

    private struct CacheEntry {
        let resource: SYPlayerResource
        let expiresAt: Date
    }

    private var camerasById: [CameraID: CameraObject]
    private let ttl: TimeInterval
    private let transportPolicy: CameraStreamTransportPolicy
    private let iceServers: [String]
    private let previewImageProvider: ImageProviding = SYImageProvider()

    private var cache: [CameraID: CacheEntry] = [:]
    private var inFlight: [CameraID: UUID] = [:]

    init(
        cameras: [CameraObject],
        ttl: TimeInterval = 20,
        transportPolicy: CameraStreamTransportPolicy,
        iceServers: [String] = []
    ) {
        self.camerasById = cameras.dictionaryByIdKeepingFirst()
        self.ttl = ttl
        self.transportPolicy = transportPolicy
        self.iceServers = iceServers
    }

    init(
        camerasById: [CameraID: CameraObject],
        ttl: TimeInterval = 20,
        transportPolicy: CameraStreamTransportPolicy,
        iceServers: [String] = []
    ) {
        self.camerasById = camerasById
        self.ttl = ttl
        self.transportPolicy = transportPolicy
        self.iceServers = iceServers
    }

    // MARK: - PlayerResourceProviding

    func renewAccess(id: PlayerItemID) -> Completable? {
        // Fullscreen door playback is keyed by page index, not by server id.
        guard let camera = camerasById[id], let renewal = camera.renewal else { return nil }
        inFlight[id] = nil
        cache[id] = nil
        return renewal.refresh(camera)
            .do(onSuccess: { [weak self] updated in
                self?.camerasById[id] = updated
            })
            .asCompletable()
    }

    func fetch(id: PlayerItemID, completion: @escaping (SYPlayerResource?) -> Void) {
        guard camerasById[id]?.renewal?.isCurrent != false else {
            completion(nil)
            return
        }
        let cameraId = id
        prefetchPreview(cameraId: cameraId)
        cleanupExpired()

        if let cached = cache[cameraId], cached.expiresAt > Date() {
            touchCache(cameraId: cameraId)
            Logger.logDebug("fetch cacheHit id=\(cameraId)")
            completion(cached.resource)
            return
        }

        Logger.logDebug("fetch cacheMiss id=\(cameraId)")
        requestResource(cameraId: cameraId) { [weak self] resource in
            guard let self else { completion(resource); return }
            if let resource {
                self.store(resource: resource, cameraId: cameraId)
                self.warmupPlayback(resource: resource, cameraId: cameraId)
            }
            completion(resource)
        }
    }

    func prefetch(id: PlayerItemID) {
        guard camerasById[id]?.renewal?.isCurrent != false else { return }
        let cameraId = id
        prefetchPreview(cameraId: cameraId)
        cleanupExpired()

        if let cached = cache[cameraId], cached.expiresAt > Date() {
            touchCache(cameraId: cameraId)
            prefetchHls(resource: cached.resource, cameraId: cameraId)
            warmupPlayback(resource: cached.resource, cameraId: cameraId)
            return
        }
        if inFlight[cameraId] != nil { return }

        Logger.logDebug("prefetch start id=\(cameraId)")
        requestResource(cameraId: cameraId) { [weak self] resource in
            guard let self else { return }
            guard let resource else { return }
            self.store(resource: resource, cameraId: cameraId)
            self.prefetchHls(resource: resource, cameraId: cameraId)
            self.warmupPlayback(resource: resource, cameraId: cameraId)
        }
    }

    func cancelPrefetch(id: PlayerItemID) {
        // Реальной отмены нет (updateURLAndExec callback-based),
        // делаем “логическую” отмену: сбросим request token — ответ будет проигнорирован.
        let cameraId = id
        Logger.logDebug("cancelPrefetch id=\(cameraId)")
        inFlight[cameraId] = nil
    }
}

private extension CameraStreamProvider {
    func requestResource(cameraId: CameraID, completion: @escaping (SYPlayerResource?) -> Void) {
        guard let camera = camerasById[cameraId] else {
            Logger.logError("requestResource missing camera id=\(cameraId)")
            completion(nil)
            return
        }

        let rid = UUID()
        inFlight[cameraId] = rid

        camera.updateURLAndExec { [weak self] urlString in
            guard let self else { return }
            guard inFlight[cameraId] == rid else {
                Logger.logDebug("requestResource ignored id=\(cameraId)")
                return
            } // “отменили/передумали”

            inFlight[cameraId] = nil

            guard let url = URL(string: urlString) else {
                Logger.logError("requestResource invalid URL id=\(cameraId)")
                completion(nil)
                return
            }

            let hlsVideo = SYPlayerResourceVideo(url: url)
            let videos: [SYPlayerResourceVideo]
            switch transportPolicy {
            case .hlsOnly:
                videos = [hlsVideo]
            case .webRTCPreferred:
                videos = camera.whepURL.map {
                    [SYPlayerResourceVideo(whepEndpointURL: $0, iceServers: self.iceServers), hlsVideo]
                } ?? [hlsVideo]
            }

            let resource = SYPlayerResource(
                videos: videos,
                previewImage: URL(string: camera.previewURL),
                name: camera.name,
                videoType: .online,
                hasSound: camera.hasSound
            )

            completion(resource)
        }
    }

    func cleanupExpired() {
        let now = Date()
        cache = cache.filter { $0.value.expiresAt > now }
    }

    func store(resource: SYPlayerResource, cameraId: CameraID) {
        cache[cameraId] = CacheEntry(
            resource: resource,
            expiresAt: Date().addingTimeInterval(ttl)
        )
    }

    func touchCache(cameraId: CameraID) {
        guard let cached = cache[cameraId] else { return }
        store(resource: cached.resource, cameraId: cameraId)
    }

    func prefetchPreview(cameraId: CameraID) {
        guard let camera = camerasById[cameraId],
              let url = URL(string: camera.previewURL)
        else {
            return
        }

        let startedAt = Date()
        Logger.logDebug(
            "prefetch preview start id=\(cameraId) type=\(url.pathExtension.lowercased())"
        )
        previewImageProvider.prefetch(
            key: OnlineCameraPreviewRequest.key(cameraId: cameraId, url: url),
            source: OnlineCameraPreviewRequest.source(url: url),
            cachePolicy: .refresh(after: OnlineCameraPreviewRequest.cacheInterval)
        ) { image in
            let elapsed = Date().timeIntervalSince(startedAt)
            let result = image == nil ? "failed" : "finished"
            Logger.logDebug(
                "prefetch preview \(result) id=\(cameraId) elapsed=\(String(format: "%.3f", elapsed))s"
            )
        }
    }

    func prefetchHls(resource: SYPlayerResource, cameraId: CameraID) {
        let urls = resource.videos.compactMap { video -> URL? in
            guard case .hls(let url) = video.source else {
                return nil
            }
            return url
        }
        guard !urls.isEmpty else { return }
        Logger.logDebug("prefetch hls id=\(cameraId) urls=\(urls.count)")
        SYPlayerConfig.shared.prefetch(urls: urls, maxCount: 3)
    }

    func warmupPlayback(resource: SYPlayerResource, cameraId: CameraID) {
        guard resource.videoType == .online else { return }

        let urls = resource.videos.map(\.url).filter { $0.pathExtension.lowercased() == "m3u8" }
        guard !urls.isEmpty else { return }
        urls.forEach { SYPlayerAssetWarmupStore.shared.warmup(url: $0) }
    }
}
