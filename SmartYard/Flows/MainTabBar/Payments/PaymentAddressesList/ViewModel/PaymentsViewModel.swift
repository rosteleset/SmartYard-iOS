//
//  PaymentsViewModel.swift
//  SmartYard
//
//  Created by admin on 06/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import XCoordinator

class PaymentsViewModel: BaseViewModel {
    
    private let apiWrapper: APIWrapper
    private let router: WeakRouter<PaymentsRoute>
    
    private let items = BehaviorSubject<[APIPaymentsListAddress]>(value: [])
    
    init(
        apiWrapper: APIWrapper,
        router: WeakRouter<PaymentsRoute>
    ) {
        self.apiWrapper = apiWrapper
        self.router = router
    }
    
    // swiftlint:disable:next function_body_length
    func transform(_ input: Input) -> Output {
        let activityTracker = ActivityTracker()
        let errorTracker = ErrorTracker()
        
        input.itemSelected
            .withLatestFrom(items.asDriver(onErrorJustReturn: [APIPaymentsListAddress]())) { ($0, $1) }
            .drive(
                onNext: { [weak self] args in
                    let (indexPath, items) = args
                    self?.logPaymentStartTapped(source: "payments_list")
                    self?.router.trigger(
                        .contractPay(
                            index: indexPath.row,
                            items: items
                        )
                    )
                }
            )
            .disposed(by: disposeBag)
        
        // MARK: Запрос на обновление, который должен скрывать все происходящее за скелетоном
        let interactionBlockingRequestTracker = ActivityTracker()
        
        let blockingRefresh = Driver
            .merge(
                NotificationCenter.default.rx.notification(.addressDeleted).asDriverOnErrorJustComplete().mapToVoid(),
                NotificationCenter.default.rx.notification(.addressAdded).asDriverOnErrorJustComplete().mapToVoid(),
                NotificationCenter.default.rx.notification(.paymentCompleted).asDriverOnErrorJustComplete().mapToVoid(),
                .just(())
            )
            .flatMapLatest { [weak self] _ -> Driver<GetPaymentsListResponseData?> in
                guard let self = self else {
                    return .empty()
                }
                
                return
                    self.apiWrapper.getPaymentsList()
                        .trackActivity(interactionBlockingRequestTracker)
                        .trackError(errorTracker)
                        .asDriver(onErrorJustReturn: nil)
            }
        
        // MARK: Запрос на обновление, который вызван рефреш контролом
        
        let reloadingFinishedSubject = PublishSubject<Void>()
        let reloadingFinished = reloadingFinishedSubject.asDriverOnErrorJustComplete()
        
        let nonBlockingRefresh = input.refreshDataTrigger
            .asDriver()
            .delay(.milliseconds(1000))
            .flatMapLatest { [weak self] _ -> Driver<GetPaymentsListResponseData?> in
                guard let self = self else {
                    return .empty()
                }
                
                return
                    self.apiWrapper.getPaymentsList(forceRefresh: true)
                        .trackError(errorTracker)
                        .asDriver(onErrorJustReturn: nil)
            }
            .do(
                onNext: { _ in
                    reloadingFinishedSubject.onNext(())
                }
            )
        
        Driver
            .merge(blockingRefresh, nonBlockingRefresh)
            .ignoreNil()
            .drive(
                onNext: { [weak self] data in
                    self?.items.onNext(data)
                    if data.count == 1 {
                        self?.logPaymentStartTapped(source: "single_contract_auto_open")
                        self?.router.trigger(
                            .contractPay(
                                index: 0,
                                items: data
                            )
                        )
                    }
                }
            )
            .disposed(by: disposeBag)
        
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
        
        return Output(
            itemModels: items.asDriver(onErrorJustReturn: []),
            isLoading: activityTracker.asDriver(),
            reloadingFinished: reloadingFinished,
            shouldBlockInteraction: interactionBlockingRequestTracker.asDriver()
        )
    }
    
}

private extension PaymentsViewModel {

    func logPaymentStartTapped(source: String) {
        AppAnalytics.log(
            AppAnalyticsEvent.paymentStartTapped(
                paymentType: AnalyticsValue.unknown,
                amountRange: nil,
                source: source
            )
        )
    }
}

extension PaymentsViewModel {
    
    struct Input {
        let itemSelected: Driver<IndexPath>
        let refreshDataTrigger: Driver<Void>
    }
    
    struct Output {
        let itemModels: Driver<[APIPaymentsListAddress]>
        let isLoading: Driver<Bool>
        let reloadingFinished: Driver<Void>
        let shouldBlockInteraction: Driver<Bool>
    }
    
}
