//
//  SelectCameraContainerViewModel.swift
//  SmartYard
//
//  Created by Mad Brains on 13.04.2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import RxCocoa
import RxSwift
import XCoordinator

final class SelectCameraContainerViewModel: BaseViewModel {

    private let address: String
    private let cameras: [CameraObject]
    private let preselectedCameraId: CameraID

    private let camerasById: [CameraID: CameraObject]

    private let apiWrapper: APIWrapper
    private let router: WeakRouter<HomeRoute>

    private let selectedCameraId: BehaviorSubject<CameraID?>
    private let rangesForCamera = BehaviorSubject<[APIArchiveRange]?>(value: nil)

    private let rangesDisposable = SerialDisposable()
    private let rangesLoadingTracker = ActivityTracker()
    private let errorTracker = ErrorTracker()

    init(
        apiWrapper: APIWrapper,
        address: String,
        cameras: [CameraObject],
        selectedCamera: CameraObject,
        router: WeakRouter<HomeRoute>
    ) {
        let cameras = cameras
        self.address = address
        self.cameras = cameras
        self.preselectedCameraId = selectedCamera.id
        self.camerasById = cameras.dictionaryByIdKeepingFirst()

        self.router = router
        self.apiWrapper = apiWrapper

        self.selectedCameraId = BehaviorSubject<CameraID?>(value: selectedCamera.id)
    }

    func transform(_ input: Input) -> Output {

        input.backTrigger
            .drive(onNext: { [weak self] in
                self?.router.trigger(.back)
            })
            .disposed(by: disposeBag)

        input.selectedCameraIdTrigger
            .drive { [weak self] id in
                self?.selectedCameraId.onNext(id)
            }
            .disposed(by: disposeBag)

        selectedCameraId
            .asDriver(onErrorJustReturn: nil)
            .distinctUntilChanged()
            .do { [weak self] _ in
                self?.rangesForCamera.onNext(nil)
            }
            .ignoreNil()
            .drive { [weak self] id in
                guard let self, let camera = camerasById[id] else { return }
                logCameraStreamStartRequested(source: "camera_selector", streamType: "live")
                updateAvailableDates(camera: camera)
            }
            .disposed(by: disposeBag)

        bindDateSelection(
            input.selectedDateTrigger,
            cancel: input.backTrigger
        )

        let isArchiveAvailable = rangesForCamera
            .map { !($0?.isEmpty ?? true) }
            .asDriver(onErrorJustReturn: false)
            .distinctUntilChanged()

        return Output(
            address: .just(address),
            cameraConfiguration: .just((cameras: cameras, preselectedCameraId: preselectedCameraId)),
            rangesForCurrentCamera: rangesForCamera.asDriver(onErrorJustReturn: nil),
            isArchiveAvailable: isArchiveAvailable,
            areRangesBeingLoaded: rangesLoadingTracker.asDriver()
        )
    }

    private func bindDateSelection(
        _ selection: Driver<Date>,
        cancel: Driver<Void>
    ) {
        selection
            .withLatestFrom(selectedCameraId.asDriver(onErrorJustReturn: nil)) { ($0, $1) }
            .withLatestFrom(rangesForCamera.asDriver(onErrorJustReturn: nil)) { ($0, $1) }
            .flatMapLatest { [weak self] args -> Driver<HomeRoute> in
                let ((date, cameraId), ranges) = args
                guard let self, let cameraId, let camera = camerasById[cameraId], let ranges else {
                    return .empty()
                }
                return camera.freshForArchive()
                    .trackActivity(rangesLoadingTracker)
                    .map { updated in
                        HomeRoute.playArchiveVideo(
                            camera: updated,
                            date: date,
                            availableRanges: ranges
                        )
                    }
                    .take(until: selectedCameraId.filter { $0 != cameraId })
                    .take(until: cancel.asObservable())
                    .asDriver { error in
                        .just(.alert(
                            title: L10n.Common.error,
                            message: error.localizedDescription
                        ))
                    }
            }
            .drive(with: self) { owner, route in
                if case .playArchiveVideo = route {
                    owner.logCameraStreamStartRequested(
                        source: "archive_date",
                        streamType: "archive"
                    )
                }
                owner.router.trigger(route)
            }
            .disposed(by: disposeBag)
    }

    private func updateAvailableDates(camera: CameraObject) {
        let disposable = apiWrapper
            .getArchiveRanges(camera)
            .trackActivity(rangesLoadingTracker)
            .trackError(errorTracker)
            .asDriver(onErrorJustReturn: nil)
            .ignoreNil()
            .drive { [weak self] ranges in
                self?.rangesForCamera.onNext(ranges)
            }

        rangesDisposable.disposable = disposable
    }
}

private extension SelectCameraContainerViewModel {

    func logCameraStreamStartRequested(source: String, streamType: String) {
        AppAnalytics.log(
            AppAnalyticsEvent.cameraStreamStartRequested(
                screen: "camera_details",
                source: source,
                cameraType: AnalyticsValue.unknown,
                streamType: streamType
            )
        )
    }
}

extension SelectCameraContainerViewModel {
    struct Input {
        let selectedCameraIdTrigger: Driver<CameraID>
        let selectedDateTrigger: Driver<Date>
        let backTrigger: Driver<Void>
    }

    struct Output {
        let address: Driver<String>
        let cameraConfiguration: Driver<(cameras: [CameraObject], preselectedCameraId: CameraID)>
        let rangesForCurrentCamera: Driver<[APIArchiveRange]?>
        let isArchiveAvailable: Driver<Bool>
        let areRangesBeingLoaded: Driver<Bool>
    }
}
