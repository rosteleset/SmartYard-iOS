//
//  MotionEventArchiveOpener.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation
import RxSwift

final class MotionEventArchiveOpener {

    private let apiWrapper: APIWrapper
    private let disposeBag = DisposeBag()

    init(apiWrapper: APIWrapper) {
        self.apiWrapper = apiWrapper
    }

    func open(houseId: String, cameraId: CameraID, date: Date, trigger: @escaping (HomeRoute) -> Void) {
        apiWrapper.getAllCCTV(houseId: houseId)
            .flatMap { [apiWrapper] response -> Single<(CameraObject, [APIArchiveRange])?> in
                guard let match = (response ?? []).enumerated().first(where: { $0.element.id == cameraId }) else {
                    return .just(nil)
                }

                let camera = Self.makeCamera(match.element, cameraNumber: match.offset + 1)

                return apiWrapper.getArchiveRanges(camera)
                    .map { ranges in (camera, ranges ?? []) }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(
                onSuccess: { result in
                    guard let (camera, ranges) = result else {
                        trigger(.alert(title: L10n.Common.error, message: L10n.QuickAction.FirstAddress.camerasNotFound))
                        return
                    }

                    trigger(.playArchiveVideo(camera: camera, date: date, availableRanges: ranges, initialPosition: date))
                },
                onFailure: { error in
                    trigger(.alert(title: L10n.Common.error, message: error.localizedDescription))
                }
            )
            .disposed(by: disposeBag)
    }

    private static func makeCamera(_ element: APICCTV, cameraNumber: Int) -> CameraObject {
        CameraObject(
            id: element.id,
            position: element.coordinate,
            cameraNumber: cameraNumber,
            name: element.name,
            video: element.video,
            token: element.token,
            serverType: element.serverType,
            hlsMode: element.hlsMode,
            hasSound: element.hasSound,
            hasMotionDetection: element.hasMotionDetection
        )
    }

}
