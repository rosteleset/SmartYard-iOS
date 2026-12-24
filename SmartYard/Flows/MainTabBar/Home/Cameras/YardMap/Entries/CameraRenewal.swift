//
//  CameraRenewal.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation
import RxSwift

struct CameraRenewal: Equatable {
    let api: APIWrapper
    let policy: CameraAccessPolicy

    static func == (
        lhs: Self,
        rhs: Self
    ) -> Bool {
        lhs.api === rhs.api && lhs.policy == rhs.policy
    }

    var isCurrent: Bool {
        policy.isCurrent(
            backend: api.accessService.backendURL,
            sessionToken: api.accessService.accessToken
        )
    }

    func refresh(_ camera: CameraObject) -> Single<CameraObject> {
        guard isCurrent else { return .error(NSError.APIWrapperError.noDataError) }
        let request: Single<CameraObject?>
        switch policy.source {
        case .door:
            request = api.getCamMap(forceRefresh: true).map { entries in
                let matching = entries?.filter {
                    policy.matchesDoor(
                        id: $0.id,
                        entranceId: $0.entranceId,
                        url: $0.url,
                        originalId: camera.id,
                        originalURL: camera.baseURLString
                    )
                }
                guard matching?.count == 1, let entry = matching?.first else { return nil }
                return entry.playbackCamera(
                    using: api,
                    name: camera.name
                )
            }
        case .overview:
            request = matchingCamera(
                camera,
                in: api.getOverviewCCTV(forceRefresh: true)
            )
        case let .yard(houseId):
            request = matchingCamera(
                camera,
                in: api.getAllCCTV(
                    houseId: houseId,
                    forceRefresh: true
                )
            )
        }

        return request.observe(on: MainScheduler.instance).map { updated in
            guard isCurrent, var updated,
                  updated.serverType == .flussonic,
                  CameraAccessPolicy.isPersonal(updated.token),
                  !updated.baseURLString.isEmpty else {
                throw NSError.APIWrapperError.noDataError
            }
            updated.renewal = self
            return updated
        }
    }

    private func matchingCamera(
        _ camera: CameraObject,
        in response: Single<[APICCTV]?>
    ) -> Single<CameraObject?> {
        response.map { entries in
            guard let entry = entries?.first(where: { $0.id == camera.id }) else { return nil }
            return CameraObject(
                id: entry.id,
                position: entry.coordinate,
                cameraNumber: camera.cameraNumber,
                name: entry.name,
                video: entry.video,
                token: entry.token,
                serverType: entry.serverType,
                hlsMode: entry.hlsMode,
                hasSound: entry.hasSound
            )
        }
    }
}

extension CameraObject {
    func renewable(
        using api: APIWrapper,
        source: CameraAccessPolicy.Source
    ) -> CameraObject {
        guard serverType == .flussonic, CameraAccessPolicy.isPersonal(token) else { return self }
        guard let policy = CameraAccessPolicy(
            source: source,
            backend: api.accessService.backendURL,
            sessionToken: api.accessService.accessToken,
            cameraToken: token
        ) else { return self }
        var copy = self
        copy.renewal = CameraRenewal(
            api: api,
            policy: policy
        )
        return copy
    }

    func freshForArchive() -> Single<CameraObject> {
        renewal?.refresh(self) ?? .just(self)
    }
}

extension APICamMap {
    func playbackCamera(
        using api: APIWrapper,
        name: String
    ) -> CameraObject {
        CameraObject(
            id: id,
            position: Constants.defaultMapCenterCoordinates,
            cameraNumber: 1,
            name: name,
            video: url,
            token: token,
            serverType: serverType,
            hlsMode: hlsMode,
            hasSound: hasSound
        ).renewable(
            using: api,
            source: .door(entranceId: entranceId)
        )
    }
}
