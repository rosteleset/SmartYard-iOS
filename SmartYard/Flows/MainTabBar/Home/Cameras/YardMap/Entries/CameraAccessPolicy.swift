//
//  CameraAccessPolicy.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import CryptoKit
import Foundation

struct CameraAccessPolicy: Equatable {
    enum Source: Equatable {
        case yard(houseId: String)
        case overview
        case door(entranceId: Int?)
    }

    let source: Source
    private let backend: String
    private let session: SHA256.Digest

    init?(
        source: Source,
        backend: String,
        sessionToken: String?,
        cameraToken: String
    ) {
        guard let sessionToken, !sessionToken.isEmpty, Self.isPersonal(cameraToken) else { return nil }
        self.source = source
        self.backend = backend
        session = SHA256.hash(data: Data(sessionToken.utf8))
    }

    func isCurrent(
        backend: String,
        sessionToken: String?
    ) -> Bool {
        guard self.backend == backend, let sessionToken else { return false }
        return session == SHA256.hash(data: Data(sessionToken.utf8))
    }

    // camMap.id is a doorphone, not a camera. Older responses can omit entranceId.
    func matchesDoor(
        id: Int,
        entranceId: Int?,
        url: String,
        originalId: Int,
        originalURL: String
    ) -> Bool {
        guard case let .door(expected) = source, id == originalId else { return false }
        if let expected { return entranceId == expected }
        return url == originalURL
    }

    static func isPersonal(_ token: String) -> Bool {
        token.hasPrefix("R1.") && token.count > 3
    }

    static func previewKey(
        cameraId: Int,
        url: URL
    ) -> String {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let token = components?.queryItems?.first { $0.name == "token" }?.value
        components?.query = nil
        components?.fragment = nil
        let key = "online-camera-preview-v2:\(cameraId):\(components?.string ?? url.path)"
        guard let token, isPersonal(token) else { return key }
        return key + ":" + Data(SHA256.hash(data: Data(token.utf8))).base64EncodedString()
    }

    struct Retry {
        private var attempted = false

        mutating func beginIfNeeded(
            selectedId: Int?,
            loadedId: Int?
        ) -> Bool {
            guard let selectedId, selectedId == loadedId, !attempted else { return false }
            attempted = true
            return true
        }
    }
}
