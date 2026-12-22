//
//  CityMapViewModel.swift
//  SmartYard
//
//  Created by Александр Васильев on 27.01.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import XCoordinator
import RxSwift
import RxCocoa
import CoreLocation

final class CityCameraViewModel: BaseViewModel {
    
    private let apiWrapper: APIWrapper
    private let router: WeakRouter<CityCamsRoute>
    private let camera: CityCameraObject
    let parkingStore: ParkingStore?
    private let youTubeVideos = ReplaySubject<[YouTubeVideo]>.create(bufferSize: 1)
    private let reloadingFinishedSubject = PublishSubject<Void>()
    
    init(camera: CityCameraObject, apiWrapper: APIWrapper, router: WeakRouter<CityCamsRoute>) {
        self.camera = camera
        self.apiWrapper = apiWrapper
        self.router = router
        guard UserDefaults.standard.showsParkingOnCityMap, camera.parking != nil else {
            parkingStore = nil
            return
        }
        parkingStore = ParkingStore(
            detail: { apiWrapper.getParking(cameraID: camera.id) },
            frame: apiWrapper.getParkingFrame,
            onUpdate: { camera.parking = $0 }
        )
    }
    
    fileprivate func loadVideos(errorTracker: ErrorTracker, forceRefresh: Bool = false) {
        apiWrapper.getYouTubeVideo(cameraId: camera.id, forceRefresh: forceRefresh)
            .trackError(errorTracker)
            .asDriver(onErrorJustReturn: nil)
            .drive(with: self) { owner, videos in
                owner.youTubeVideos.onNext(videos ?? [])
                owner.reloadingFinishedSubject.onNext(())
            }
            .disposed(by: disposeBag)
    }
    
    func transform(_ input: Input) -> Output {
        let errorTracker = ErrorTracker()
        
        errorTracker.asDriver()
            .drive(
                onNext: { [weak self] error in
                    self?.router.trigger(
                        .alert(
                            title: L10n.Common.error,
                            message: error.localizedDescription
                        )
                    )
                }
            )
            .disposed(by: disposeBag)
        
        input.backTrigger
            .drive(
                onNext: { [weak self] in
                    self?.router.trigger(.back)
                }
            )
            .disposed(by: disposeBag)
        
        bindVideoActions(input, errorTracker: errorTracker)

        loadVideos(errorTracker: errorTracker)

        return Output(
            reloadingFinished: reloadingFinishedSubject.asDriverOnErrorJustComplete(),
            camera: self.camera,
            videos: youTubeVideos.asDriver(onErrorJustReturn: [])
        )
    }

    private func bindVideoActions(_ input: Input, errorTracker: ErrorTracker) {
        input.videoTrigger
            .drive(
                onNext: { [weak self] urlString in
                    guard let self = self,
                          let url = URL(string: urlString) else {
                        return
                    }
                    self.router.trigger(.youTubeSafari(url: url))
                }
            )
            .disposed(by: disposeBag)
        
        input.requestRecordTrigger
            .drive(
                onNext: { [weak self] in
                    guard let self = self else {
                        return
                    }
                    self.router.trigger(.requestRecord(selectedCamera: self.camera))
                }
            )
            .disposed(by: disposeBag)
        
        input.refreshDataTrigger
            .drive(
                onNext: { [weak self] in
                    self?.loadVideos(errorTracker: errorTracker, forceRefresh: true)
                }
            )
            .disposed(by: disposeBag)
    }
    
}

extension CityCameraViewModel {
    
    struct Input {
        let backTrigger: Driver<Void>
        let videoTrigger: Driver<String>
        let requestRecordTrigger: Driver<Void>
        let refreshDataTrigger: Driver<Void>
    }
    
    struct Output {
        let reloadingFinished: Driver<Void>
        let camera: CityCameraObject
        let videos: Driver<[YouTubeVideo]>
    }
    
}

