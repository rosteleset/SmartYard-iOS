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

final class WebViewModel: BaseViewModel {
    
    private let apiWrapper: APIWrapper
    private let router: WeakRouter<WebViewRoute>
    private let url: URL?
    private let content: String?
    private let baseURL: String?
    private let networkStateProvider: NetworkStateProviding

    init(
        apiWrapper: APIWrapper,
        router: WeakRouter<WebViewRoute>,
        url: URL? = nil,
        content: String? = nil,
        baseURL: String? = nil,
        networkStateProvider: NetworkStateProviding
    ) {
        self.apiWrapper = apiWrapper
        self.router = router
        self.url = url
        self.content = content
        self.baseURL = baseURL
        self.networkStateProvider = networkStateProvider
    }
    
    func transform(_ input: Input) -> Output {
        let activityTracker = ActivityTracker()
        
        bindNavigation(input)

        let urlToLoadSubject = PublishSubject<URL>()
        
        /// content, baseURL
        let contentToLoadSubject = PublishSubject<(String, String)>()
        
        let hasNetworkBecomeReachable = networkStateProvider.state
            .asDriver(onErrorDriveWith: .empty())
            .distinctUntilChanged()
            .filter { $0 == .online }
            .skip(1)
            .withLatestFrom(input.isViewVisible)
            .filter { $0 }
            .mapToVoid()

        Driver
            .merge(
                input.viewWillAppearTrigger.distinctUntilChanged().mapToVoid(),
                hasNetworkBecomeReachable
            )
            .drive(
                onNext: { [weak self] _ in
                    guard let self = self else {
                        return
                    }
                    if let url = self.url {
                        urlToLoadSubject.onNext(url)
                    } else {
                        guard let content = self.content, let baseURL = self.baseURL else {
                            return
                        }
                        
                        contentToLoadSubject.onNext((content, baseURL))
                    }
                }
            )
            .disposed(by: disposeBag)
        
        return Output(
            loadURL: urlToLoadSubject.asDriverOnErrorJustComplete(),
            loadContent: contentToLoadSubject.asDriverOnErrorJustComplete(),
            isLoading: activityTracker.asDriver()
        )
    }

    private func bindNavigation(_ input: Input) {
        input.openUrlTrigger
            .drive(
                onNext: { [weak self] url, transition in
                    switch transition {
                    case .popup:
                        self?.router.trigger(
                            .webViewPopup(
                                url: url
                            )
                        )

                    case .replace:
                        self?.router.trigger(
                            .webView(
                                url: url,
                                push: false
                            ),
                            with: TransitionOptions(animated: false)
                        )
                    case .push:
                        self?.router.trigger(
                            .webView(
                                url: url,
                                push: true
                            )
                        )
                    }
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
    }
    
}

extension WebViewModel {
    
    struct Input {
        let viewWillAppearTrigger: Driver<Bool>
        let isViewVisible: Driver<Bool>
        let shareUrlTrigger: Driver<URL>
        let backTrigger: Driver<Void>
        let openUrlTrigger: Driver<(URL, TransitionType)>
    }
    
    struct Output {
        let loadURL: Driver<URL>
        let loadContent: Driver<(String, String)>
        let isLoading: Driver<Bool>
    }
    
}

extension URL {
    var smartYardTransition: (URL, TransitionType)? {
        if let url = removingWebViewMarker("#smart-yard-push") {
            return (url, .push)
        }
        if let url = removingWebViewMarker("#smart-yard-popup") {
            return (url, .popup)
        }
        if let url = removingWebViewMarker("#smart-yard-replace") {
            return (url, .replace)
        }
        return nil
    }

    func removingWebViewMarker(_ marker: String) -> URL? {
        guard relativeString.contains(marker) else { return nil }
        return URL(string: absoluteString.replacingOccurrences(ofPattern: marker, withTemplate: ""))
    }
}
