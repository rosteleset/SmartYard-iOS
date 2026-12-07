//
//  PaymentsCoordinator.swift
//  SmartYard
//
//  Created by admin on 06/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import XCoordinator
import SafariServices
import RxSwift
import RxCocoa

enum PaymentsRoute: Route {
    
    case main
    case alert(title: String, message: String)
//    case contractPay(address: String, items: [APIPaymentsListAccount])
    case contractPay(index: Int, items: [APIPaymentsListAddress])
    case back
    case dismiss
    case dismissAndOpen(url: URL)
    case safariPage(url: URL)
    case webView(url: URL)
    case webViewFromContent(content: String, baseURL: String)
    
    case paymentPopup(
        apiWrapper: APIWrapper,
        clientId: String,
        recommendedSum: Double?,
        constracNumber: String?
    )
    
}

final class PaymentsCoordinator: NavigationCoordinator<PaymentsRoute>, HasDisposeBag {
    
    let apiWrapper: APIWrapper
    private let networkStateProvider: NetworkStateProviding
    var childCoordinator: WebViewCoordinator?
    
    init(
        apiWrapper: APIWrapper,
        networkStateProvider: NetworkStateProviding
    ) {
        self.apiWrapper = apiWrapper
        self.networkStateProvider = networkStateProvider

        if self.apiWrapper.accessService.paymentsUrl.isEmpty {
            super.init(initialRoute: .main)
        } else {
            if let url = URL(string: self.apiWrapper.accessService.paymentsUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)) {
                super.init(initialRoute: .webView(url: url))
            } else {
                super.init(initialRoute: .alert(
                    title: L10n.Common.error,
                    message: L10n.Payments.Error.unableToOpenPage
                ))
            }
        }
        rootViewController.setNavigationBarHidden(true, animated: false)
        subscribeToPaymentsNotifications()
    }
    
    override func prepareTransition(for route: PaymentsRoute) -> NavigationTransition {
        switch route {
        case .main:
            let vm = PaymentsViewModel(apiWrapper: apiWrapper, router: weakRouter)
            let vc = PaymentsViewController(viewModel: vm)
            return .set([vc])
            
        case let .alert(title, message):
            return .alertTransition(title: title, message: message)
            
        case let .contractPay(index, items):
            return showContractPayment(index: index, items: items)

        case .back:
            return .pop(animation: .default)
            
        case .dismiss:
            return .dismiss(animation: .default)
            
        case let .dismissAndOpen(url):
            trigger(.dismiss) { [weak self] in
                self?.trigger(.safariPage(url: url))
            }
            return .none()
            
        case let .paymentPopup(apiWrapper, clientId, recommendedSum, contractNumber):
            return showPaymentPopup(
                apiWrapper: apiWrapper,
                clientId: clientId,
                recommendedSum: recommendedSum,
                contractNumber: contractNumber
            )

        case let .safariPage(url):
            let vc = SFSafariViewController(url: url)
            return .present(vc)
            
        case let .webView(url):
            return showWebPage(url)

        case let .webViewFromContent(content, baseURL):
            let coordinator = WebViewCoordinator(
                rootVC: rootViewController,
                apiWrapper: apiWrapper,
                networkStateProvider: networkStateProvider,
                content: content,
                baseURL: baseURL,
                backButtonLabel: "",
                push: false,
                version: 2,
                paymentWebViewSecurity: PaymentWebViewSecurity(paymentURL: URL(string: baseURL))
            )
            replaceWebChild(with: coordinator)
            return .none()
        }
    }
    
    private func showContractPayment(index: Int, items: [APIPaymentsListAddress]) -> NavigationTransition {
        let viewModel = PayContractViewModel(index: index, items: items, apiWrapper: apiWrapper, router: weakRouter)
        let isOnlyAddress = items.count == 1
        let controller = PayContractViewController(viewModel: viewModel, hideNavBar: isOnlyAddress)
        return isOnlyAddress ? .set([controller]) : .push(controller)
    }

    private func showPaymentPopup(
        apiWrapper: APIWrapper,
        clientId: String,
        recommendedSum: Double?,
        contractNumber: String?
    ) -> NavigationTransition {
        let vm = PaymentPopupViewModel(
            apiWrapper: apiWrapper,
            clientId: clientId,
            recommendedSum: recommendedSum,
            contractNumber: contractNumber,
            router: weakRouter
        )

        let vc = PaymentPopupController(viewModel: vm)

        vc.modalPresentationStyle = .overFullScreen

        return .present(vc)
    }

    private func showWebPage(_ url: URL) -> NavigationTransition {
        let coordinator = WebViewCoordinator(
            rootVC: rootViewController,
            apiWrapper: apiWrapper,
            networkStateProvider: networkStateProvider,
            url: url,
            backButtonLabel: "",
            push: false,
            version: 2,
            paymentWebViewSecurity: PaymentWebViewSecurity(paymentURL: url)
        )
        replaceWebChild(with: coordinator)
        return .none()
    }

    private func replaceWebChild(with coordinator: WebViewCoordinator) {
        childCoordinator = coordinator
        children.forEach { removeChild($0) }
        addChild(coordinator)
    }

    private func subscribeToPaymentsNotifications() {
        NotificationCenter.default.rx.notification(.paymentCompleted)
            .asDriverOnErrorJustComplete()
            .mapToVoid()
            .drive(
                onNext: { [weak self] in
                    guard let self = self else {
                        return
                    }
                    
                    // MARK: Если в стеке уже есть PaymentsViewController - ничего делать не надо
                    guard !(self.rootViewController.viewControllers.contains {
                        $0 is PaymentsViewController
                    }) else {
                        return
                    }
                    
                    // MARK: Если его нет в стеке - принудительно возвращаем юзера на главный экран
                    self.trigger(.main)
                }
            )
            .disposed(by: disposeBag)
    }
}
