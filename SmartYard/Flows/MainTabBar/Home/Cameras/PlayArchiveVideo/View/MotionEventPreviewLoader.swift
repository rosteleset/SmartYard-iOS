//
//  MotionEventPreviewLoader.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import AVFoundation
import ImageIO
import UIKit

/// Загружает превью событий уменьшенными до размера карточки, не больше maxConcurrentLoads одновременно.
final class MotionEventPreviewLoader {

    struct Token: Hashable {
        fileprivate let id = UUID()
    }

    private struct Request {
        let token: Token
        let url: URL
        let type: SYImageType
        let maxPixelSize: CGFloat
        let completion: (UIImage?) -> Void
    }

    private static let maxConcurrentLoads = 4
    // ScreenshotHelper для jpegLink при части ошибок не вызывает completion, слот не должен зависнуть
    private static let timeout: TimeInterval = 20

    private var pending: [Request] = []
    private var running: [Token: () -> Void] = [:]

    func load(
        url: URL,
        type: SYImageType,
        maxPixelSize: CGFloat,
        completion: @escaping (UIImage?) -> Void
    ) -> Token {
        let request = Request(
            token: Token(),
            url: url,
            type: type,
            maxPixelSize: maxPixelSize,
            completion: completion
        )

        pending.append(request)
        startPendingIfPossible()

        return request.token
    }

    func cancel(_ token: Token) {
        pending.removeAll { $0.token == token }

        if let cancel = running.removeValue(forKey: token) {
            cancel()
            startPendingIfPossible()
        }
    }

    func cancelAll() {
        pending.removeAll()

        let cancels = running.values
        running.removeAll()
        cancels.forEach { $0() }
    }

    private func startPendingIfPossible() {
        while running.count < Self.maxConcurrentLoads, !pending.isEmpty {
            start(pending.removeFirst())
        }
    }

    private func start(_ request: Request) {
        let token = request.token

        running[token] = Self.startLoading(request) { [weak self] image in
            DispatchQueue.main.async {
                self?.finish(token, image: image, completion: request.completion)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeout) { [weak self] in
            guard let cancel = self?.running[token] else {
                return
            }

            cancel()
            self?.finish(token, image: nil, completion: request.completion)
        }
    }

    private func finish(_ token: Token, image: UIImage?, completion: (UIImage?) -> Void) {
        guard running.removeValue(forKey: token) != nil else {
            return
        }

        completion(image)
        startPendingIfPossible()
    }

    /// Возвращает обработчик отмены загрузки.
    private static func startLoading(
        _ request: Request,
        completion: @escaping (UIImage?) -> Void
    ) -> () -> Void {
        switch request.type {
        case .mp4:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: request.url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: request.maxPixelSize, height: request.maxPixelSize)
            generator.generateCGImageAsynchronously(for: .zero) { image, _, _ in
                completion(image.map { UIImage(cgImage: $0) })
            }

            return { generator.cancelAllCGImageGeneration() }

        case .jpeg:
            let task = URLSession.shared.dataTask(with: request.url) { data, _, _ in
                completion(data.flatMap { downsampledImage(from: $0, maxPixelSize: request.maxPixelSize) })
            }
            task.resume()

            return { task.cancel() }

        case .jpegLink:
            ScreenshotHelper.generateThumbnailFromVideoUrlAsync(
                url: request.url,
                forTime: .zero,
                imageType: .jpegLink
            ) { image in
                completion(image.map { downsampledImage($0, maxPixelSize: request.maxPixelSize) })
            }

            return {}
        }
    }

    private static func downsampledImage(from data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary

        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary

        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions).map { UIImage(cgImage: $0) }
    }

    private static func downsampledImage(_ image: CGImage, maxPixelSize: CGFloat) -> UIImage {
        let scale = maxPixelSize / CGFloat(max(image.width, image.height))

        guard scale < 1 else {
            return UIImage(cgImage: image)
        }

        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1

        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }
    }

}
