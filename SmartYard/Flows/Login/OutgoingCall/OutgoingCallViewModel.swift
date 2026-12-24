//
//  PinCodeViewModel.swift
//  SmartYard
//
//  Created by Mad Brains on 06.02.2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import Foundation
import RxCocoa
import RxSwift
import XCoordinator
import FirebaseMessaging

final class OutgoingCallViewModel: BaseViewModel {
    
    private let accessService: AccessService
    private let alertService: AlertService
    private let apiWrapper: APIWrapper
    private let router: WeakRouter<AppRoute>
    
    private let phoneNumber: String
    private let confirmPhone: String
    
    let activityTracker = BehaviorSubject(value: false)
    
    var timer: Timer?
    var timeEnd: Date?
    
    init(
        accessService: AccessService,
        alertService: AlertService,
        apiWrapper: APIWrapper,
        router: WeakRouter<AppRoute>,
        phoneNumber: String,
        confirmPhone: String
    ) {
        self.accessService = accessService
        self.alertService = alertService
        self.apiWrapper = apiWrapper
        self.router = router
        self.phoneNumber = phoneNumber
        self.confirmPhone = confirmPhone
    }
    
    // swift-lint:disable:next function_body_length
    func transform(input: Input) -> Output {

        input.makeCallButtonTapped
            .drive(
                onNext: { [weak self] in
                    guard let self = self else {
                        return
                    }

                    self.logMakeOutgoingCallTapped()
                    
                    if let phoneCallURL = URL(string: "tel://" + self.confirmPhone) {
                        let application = UIApplication.shared
                        if application.canOpenURL(phoneCallURL) {
                            application.open(phoneCallURL, options: [:], completionHandler: nil)
                        }
                      }
                }
            )
            .disposed(by: disposeBag)
        
        input.backButtonTapped
            .drive(
                onNext: { [weak self] in
                    self?.accessService.appState = .phoneNumber
                    
                    self?.router.trigger(.phoneNumber)
                }
            )
            .disposed(by: disposeBag)
        
        input.fixPhoneNumberButtonTapped
            .drive(
                onNext: { [weak self] in
                    self?.accessService.appState = .phoneNumber
                    
                    self?.router.trigger(.phoneNumber)
                }
            )
            .disposed(by: disposeBag)
        
        runPolling()
        
        return Output(
            phoneNumber: .just(phoneNumber),
            confirmPhoneNumber: .just(confirmPhone),
            isLoading: activityTracker.asDriver(onErrorJustReturn: false)
        )
    }
    
}

extension OutgoingCallViewModel {
    
    struct Input {
        let fixPhoneNumberButtonTapped: Driver<Void>
        let backButtonTapped: Driver<Void>
        let makeCallButtonTapped: Driver<Void>
    }
    
    struct Output {
        let phoneNumber: Driver<String>
        let confirmPhoneNumber: Driver<String>
        let isLoading: Driver<Bool>
    }
    
}

extension OutgoingCallViewModel {
    func runPolling() {
        Observable<Int>
            .interval(
                .seconds(3),
                scheduler: MainScheduler.instance
            )
            .flatMapFirst { [weak self] _ -> Observable<CheckPhoneResponseData?> in
                guard let self else { return .empty() }
                return apiWrapper.checkPhone(userPhone: accessService.phonePrefix + phoneNumber)
                    .asObservable()
            }
            .compactMap { $0 }
            .take(1)
            .observe(on: MainScheduler.instance)
            .do(
                onNext: { [weak self] data in
                    guard let self else { return }
                    activityTracker.onNext(true)
                    self.logAuthSuccess()

                    accessService.authorizeSession(
                        token: data.accessToken,
                        name: data.name,
                        phone: phoneNumber
                    )
                    accessService.appState = .userName

                    // TODO: - подумать куда заснуутуь messaging
                    Messaging.messaging().isAutoInitEnabled = true
                },
                onError: { [weak self] error in
                    self?.showCallFailure(error)
                }
            )
            .asDriverOnErrorJustComplete()
            .delay(.milliseconds(100))
            .drive(
                onNext: { [weak self] data in
                    self?.activityTracker.onNext(false)
                    self?.router.trigger(
                        .userName(
                            preloadedName: data.name
                        )
                    )
                }
            )
            .disposed(by: disposeBag)
    }
}

private extension OutgoingCallViewModel {

    func logMakeOutgoingCallTapped() {
        AppAnalytics.log(
            AppAnalyticsEvent.buttonTapped(
                screen: "auth",
                button: "make_outgoing_call"
            )
        )
    }

    func logAuthCodeConfirmationFailed(_ error: Error) {
        AppAnalytics.log(
            AppAnalyticsEvent.authCodeConfirmationFailed(
                source: "outgoing_call",
                errorCode: AnalyticsError.code(from: error),
                safeMessage: AnalyticsError.safeMessage(from: error)
            )
        )
    }

    func logAuthSuccess() {
        AppAnalytics.log(AppAnalyticsEvent.authCodeConfirmed(source: "outgoing_call"))
        AppAnalytics.log(AppAnalyticsEvent.authSuccess(source: "outgoing_call"))
    }

    func showCallFailure(_ error: Error) {
        logAuthCodeConfirmationFailed(error)
        let okAction = UIAlertAction(
            title: L10n.Common.ok,
            style: .default,
            handler: { [weak self] _ in
                self?.accessService.appState = .phoneNumber
                self?.router.trigger(.phoneNumber)
            }
        )
        alertService.showDialog(
            title: L10n.Common.error,
            message: error.localizedDescription,
            preferredStyle: .alert,
            actions: [okAction],
            priority: 250
        )
    }
}
