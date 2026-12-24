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

final class CityMapViewModel: BaseViewModel {
    
    private let apiWrapper: APIWrapper
    private let router: WeakRouter<CityCamsRoute>
    
    private let cameras = PublishSubject<[CityCameraObject]>()
    
    init(apiWrapper: APIWrapper, router: WeakRouter<CityCamsRoute>) {
        self.apiWrapper = apiWrapper
        self.router = router
    }
    
    func transform(_ input: Input) -> Output {
        let errorTracker = ErrorTracker()
        let activityTracker = ActivityTracker()
        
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
        
        input.cameraSelected
            .withLatestFrom(cameras.asDriver(onErrorJustReturn: [])) { ($0, $1) }
            .drive(
                onNext: { [weak self] args in
                    let (cameraNum, cameras) = args
                    
                    guard let self = self,
                        let selectedCamera = (cameras.first { $0.cameraNumber == cameraNum })
                    else {
                        return
                    }
                    self.router.trigger(
                        .cameraContainer(
                            selectedCamera: selectedCamera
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
        
        loadCameras(
            on: input.reload,
            errorTracker: errorTracker,
            activityTracker: activityTracker
        )

        return Output(
            cameras: cameras.asDriver(onErrorJustReturn: []),
            isLoading: activityTracker.asDriver()
        )
    }

    private func loadCameras(
        on reload: Driver<Void>,
        errorTracker: ErrorTracker,
        activityTracker: ActivityTracker
    ) {
        reload
            .flatMapLatest { [weak self] _ -> Driver<OverviewCCTVResponseData> in
                guard let self else { return .empty() }
                return apiWrapper.getOverviewCCTV(forceRefresh: true)
                    .trackError(errorTracker)
                    .trackActivity(activityTracker)
                    .compactMap { $0 }
                    .asDriver { error in
                        switch (error as NSError).code {
                        case 401, 403, 3001: return .just([])
                        default: return .empty()
                        }
                    }
            }
            .map { [apiWrapper] response in
                response.enumerated().map { offset, element in
                    CityCameraObject(
                        camera: element,
                        number: offset + 1,
                        api: apiWrapper
                    )
                }
            }
            .drive(
                onNext: { [weak self] in
                    self?.cameras.onNext($0)
                }
            )
            .disposed(by: disposeBag)
    }
    
}

extension CityMapViewModel {
    
    struct Input {
        let reload: Driver<Void>
        let cameraSelected: Driver<Int>
        let backTrigger: Driver<Void>
    }
    
    struct Output {
        let cameras: Driver<[CityCameraObject]>
        let isLoading: Driver<Bool>
    }
    
}

