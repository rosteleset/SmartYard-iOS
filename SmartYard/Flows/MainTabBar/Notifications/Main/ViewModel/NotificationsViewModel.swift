//
//  NotificationsViewModel.swift
//  SmartYard
//
//  Created by admin on 23/03/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import XCoordinator

final class NotificationsViewModel: BaseViewModel {
    
    private let apiWrapper: APIWrapper
    private let pushNotificationService: PushNotificationService
    private let logoutHelper: LogoutHelper
    private let alertService: AlertService
    private let router: WeakRouter<NotificationsRoute>
    private let networkStateProvider: NetworkStateProviding

    init(
        apiWrapper: APIWrapper,
        pushNotificationService: PushNotificationService,
        logoutHelper: LogoutHelper,
        alertService: AlertService,
        router: WeakRouter<NotificationsRoute>,
        networkStateProvider: NetworkStateProviding
    ) {
        self.apiWrapper = apiWrapper
        self.pushNotificationService = pushNotificationService
        self.logoutHelper = logoutHelper
        self.alertService = alertService
        self.router = router
        self.networkStateProvider = networkStateProvider
    }
    
    func transform(_ input: Input) -> Output {
        let errorTracker = ErrorTracker()
        let activityTracker = ActivityTracker()
        
        bindErrors(errorTracker, activityTracker: activityTracker)

        input.shareUrlTrigger
            .drive(
                onNext: { [weak self] url in
                    self?.router.trigger(.share(items: [url]))
                }
            )
            .disposed(by: disposeBag)
        
        let inboxResponseSubject = BehaviorSubject<InboxResponseData?>(value: nil)
        
        let newMessageRefresh = NotificationCenter.default.rx.notification(.newInboxMessageReceived)
            .asDriverOnErrorJustComplete()
            .withLatestFrom(input.isViewVisible)
            .isTrue()
            .mapToVoid()
        
        let hasNetworkBecomeReachable = networkStateProvider.state
            .asDriver(onErrorDriveWith: .empty())
            .distinctUntilChanged()
            .filter { $0 == .online }
            .skip(1)
            .withLatestFrom(input.isViewVisible)
            .filter { $0 }
            .mapToVoid()

        Driver
            .merge(input.viewWillAppearTrigger.mapToVoid(), newMessageRefresh, hasNetworkBecomeReachable)
            .debounce(.milliseconds(500))
            .flatMapLatest { [weak self] _ -> Driver<InboxResponseData?> in
                guard let self = self else {
                    return .empty()
                }
                
                return self.apiWrapper.inbox()
                    .trackActivity(activityTracker)
                    .trackError(errorTracker)
                    .asDriver(onErrorJustReturn: nil)
            }
            .ignoreNil()
            .drive(
                onNext: { [weak self] response in
                    self?.pushNotificationService.deleteAllDeliveredNotifications(withActionType: .inbox)
                    self?.pushNotificationService.synchronizeBadgeCount()
                    
                    inboxResponseSubject.onNext(response)
                }
            )
            .disposed(by: disposeBag)
        
        return Output(
            inboxResponse: inboxResponseSubject.asDriver(onErrorJustReturn: nil),
            isLoading: activityTracker.asDriver()
        )
    }

    private func bindErrors(_ errorTracker: ErrorTracker, activityTracker: ActivityTracker) {
        errorTracker.asDriver()
            .catchAuthorizationError { [weak self] in
                guard let self = self else {
                    return
                }

                self.logoutHelper.showAuthErrorAlert(
                    activityTracker: activityTracker,
                    errorTracker: errorTracker,
                    disposeBag: self.disposeBag
                )
            }
            .ignoreNil()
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
    }
    
}

extension NotificationsViewModel {
    
    struct Input {
        let viewWillAppearTrigger: Driver<Bool>
        let isViewVisible: Driver<Bool>
        let shareUrlTrigger: Driver<URL>
    }
    
    struct Output {
        let inboxResponse: Driver<InboxResponseData?>
        let isLoading: Driver<Bool>
    }
    
}
