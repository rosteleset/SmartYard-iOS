//
//  UserNameViewModel.swift
//  SmartYard
//
//  Created by admin on 05/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import XCoordinator

final class UserNameViewModel: BaseViewModel {
    
    private let accessService: AccessService
    private let apiWrapper: APIWrapper
    private let logoutHelper: LogoutHelper
    private let alertService: AlertService
    private let router: WeakRouter<AppRoute>
    
    init(
        accessService: AccessService,
        apiWrapper: APIWrapper,
        logoutHelper: LogoutHelper,
        alertService: AlertService,
        router: WeakRouter<AppRoute>
    ) {
        self.accessService = accessService
        self.apiWrapper = apiWrapper
        self.logoutHelper = logoutHelper
        self.alertService = alertService
        self.router = router
    }
    
    func transform(input: Input) -> Output {
        let activityTracker = ActivityTracker()
        let errorTracker = ErrorTracker()
        
        bindErrors(errorTracker, activityTracker: activityTracker)

        let prepareTransitionTrigger = PublishSubject<Void>()

        bindLegalDocument(input.legalDocumentTrigger)

        let isContinueEnabled = Driver
            .combineLatest(input.isNameValid, input.isMiddleNameValid, input.isAgreementAccepted)
            .map { $0 && $1 && $2 }

        input.continueTrigger
            .withLatestFrom(isContinueEnabled)
            .filter { $0 }
            .withLatestFrom(input.name)
            .withLatestFrom(input.middleName) { ($0, $1) }
            .compactMap { name, middleName -> (String, String?)? in
                guard let name else { return nil }
                return (name.trimmed, middleName?.trimmed)
            }
            .flatMapLatest { [weak self] args -> Driver<APIClientName?> in
                guard let self = self else {
                    return .just(nil)
                }
                
                let (name, patronymic) = args
                
                return self.apiWrapper.sendName(name: name, patronymic: patronymic)
                    .trackActivity(activityTracker)
                    .trackError(errorTracker)
                    .map { _ in APIClientName(name: name, patronymic: patronymic) }
                    .asDriver(onErrorJustReturn: nil)
            }
            .ignoreNil()
            .do(
                onNext: { [weak self] name in
                    self?.accessService.clientName = name
                    self?.accessService.appState = .main
                    
                    prepareTransitionTrigger.onNext(())
                }
            )
            .delay(.milliseconds(100))
            .drive(
                onNext: { [weak self] _ in
                    self?.router.trigger(.main)
                }
            )
            .disposed(by: disposeBag)
        
        return Output(
            isContinueEnabled: isContinueEnabled,
            agreementHTML: loadAgreementHTML(activityTracker: activityTracker),
            isLoading: activityTracker.asDriver(),
            prepareTransitionTrigger: prepareTransitionTrigger.asDriverOnErrorJustComplete()
        )
    }

    private func loadAgreementHTML(activityTracker: ActivityTracker) -> Driver<String?> {
        apiWrapper.getOptions()
            .timeout(.seconds(5), scheduler: MainScheduler.instance)
            .trackActivity(activityTracker)
            .map { $0?.privacyPolicy }
            .asDriver(onErrorJustReturn: nil)
    }

    private func bindLegalDocument(_ trigger: Driver<URL>) {
        trigger
            .drive(with: self) { owner, url in
                owner.router.trigger(.webView(url: url))
            }
            .disposed(by: disposeBag)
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

extension UserNameViewModel {
    
    struct Input {
        let name: Driver<String?>
        let middleName: Driver<String?>
        let isNameValid: Driver<Bool>
        let isMiddleNameValid: Driver<Bool>
        let isAgreementAccepted: Driver<Bool>
        let legalDocumentTrigger: Driver<URL>
        let continueTrigger: Driver<Void>
    }
    
    struct Output {
        let isContinueEnabled: Driver<Bool>
        let agreementHTML: Driver<String?>
        let isLoading: Driver<Bool>
        let prepareTransitionTrigger: Driver<Void>
    }
    
}
