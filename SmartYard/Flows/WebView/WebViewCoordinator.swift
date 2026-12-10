//
//  WebViewCoordinator.swift
//  SmartYard
//
//  Created by Александр Васильев on 05.02.2022.
//  Copyright © 2022 Sesameware. All rights reserved.
//

import UIKit
import XCoordinator
import RxSwift
import RxCocoa

enum WebViewRoute: Route {
    case alert(title: String, message: String?)
    case dialog(title: String, message: String?, actions: [UIAlertAction])
    case back
    case dismiss
    case webView(url: URL, push: Bool, refreshControl: Bool = true)
    case webViewFromContent(content: String, baseURL: String, push: Bool, refreshControl: Bool = true)
    case webViewPopup(url: URL)
}

final class WebViewCoordinator: NavigationCoordinator<WebViewRoute>, HasDisposeBag {    
    
    private let apiWrapper: APIWrapper
    private let networkStateProvider: NetworkStateProviding

    private let version: Int
    private let webViewOptions: APIExtension.WebViewOptions?
    private let paymentWebViewSecurity: PaymentWebViewSecurity?
    
    private let backButtonLabel: String
    
    init(
        rootVC: UINavigationController,
        apiWrapper: APIWrapper,
        networkStateProvider: NetworkStateProviding,
        url: URL,
        backButtonLabel: String,
        push: Bool,
        version: Int,
        refreshControl: Bool = true,
        webViewOptions: APIExtension.WebViewOptions? = nil,
        paymentWebViewSecurity: PaymentWebViewSecurity? = nil
    ) {
        self.apiWrapper = apiWrapper
        self.networkStateProvider = networkStateProvider
        self.version = version
        self.webViewOptions = webViewOptions
        self.paymentWebViewSecurity = paymentWebViewSecurity
        self.backButtonLabel = backButtonLabel
        super.init(rootViewController: rootVC, initialRoute: nil)
        trigger(.webView(url: url, push: push, refreshControl: refreshControl))
        rootViewController.setNavigationBarHidden(true, animated: false)
    }
    
    init(
        rootVC: UINavigationController,
        apiWrapper: APIWrapper,
        networkStateProvider: NetworkStateProviding,
        popupUrl: URL,
        version: Int
    ) {
        self.apiWrapper = apiWrapper
        self.networkStateProvider = networkStateProvider
        self.version = version
        self.webViewOptions = nil
        self.paymentWebViewSecurity = nil
        self.backButtonLabel = L10n.Common.back
        super.init(rootViewController: rootVC, initialRoute: nil)
        trigger(.webViewPopup(url: popupUrl))
        rootViewController.setNavigationBarHidden(true, animated: false)
    }

    init(
        rootVC: UINavigationController,
        apiWrapper: APIWrapper,
        networkStateProvider: NetworkStateProviding,
        content: String,
        baseURL: String,
        backButtonLabel: String,
        push: Bool,
        version: Int,
        refreshControl: Bool = true,
        webViewOptions: APIExtension.WebViewOptions? = nil,
        paymentWebViewSecurity: PaymentWebViewSecurity? = nil
    ) {
        self.apiWrapper = apiWrapper
        self.networkStateProvider = networkStateProvider
        self.version = version
        self.webViewOptions = webViewOptions
        self.paymentWebViewSecurity = paymentWebViewSecurity
        self.backButtonLabel = backButtonLabel
        super.init(rootViewController: rootVC, initialRoute: nil)
        trigger(.webViewFromContent(content: content, baseURL: baseURL, push: push, refreshControl: refreshControl))
        rootViewController.setNavigationBarHidden(true, animated: false)
    }
    
    // подсмотрел это идею в Issue Tracker XCoordinator - этот финт решает проблему утечки памяти,
    // когда этот координатор добавляют дочерним.
    override var viewController: UIViewController! {
            rootViewController.viewControllers.first { $0 is WebViewController }
    }
    
    override func prepareTransition(for route: WebViewRoute) -> NavigationTransition {
        switch route {
        case let .alert(title, message):
            return .alertTransition(title: title, message: message)
            
        case let .dialog(title, message, actions):
            return .dialogTransition(title: title, message: message, actions: actions)
            
        case .back:
            return .pop(animation: .default)
            
        case .dismiss:
            return .dismiss()
            
        case let .webView(url, push, refreshControl):
            let vm = WebViewModel(
                apiWrapper: apiWrapper,
                router: weakRouter,
                url: url,
                networkStateProvider: networkStateProvider
            )
            
            return pushWebView(vm, keepingCurrent: push, refreshControl: refreshControl)

        case let .webViewFromContent(content, baseURL, push, refreshControl):
            let vm = WebViewModel(
                apiWrapper: apiWrapper,
                router: weakRouter,
                content: content,
                baseURL: baseURL,
                networkStateProvider: networkStateProvider
            )
            
            return pushWebView(vm, keepingCurrent: push, refreshControl: refreshControl)

        case let .webViewPopup(url):
            let vm = WebViewModel(
                apiWrapper: apiWrapper,
                router: weakRouter,
                url: url,
                networkStateProvider: networkStateProvider
            )
            
            let vc = WebPopupController(
                viewModel: vm,
                accessToken: apiWrapper.accessService.accessToken ?? "",
                version: version,
                paymentWebViewSecurity: paymentWebViewSecurity
            )
            vc.modalPresentationStyle = .overFullScreen
            
            return .present(vc)
        }
    }

    private func pushWebView(_ vm: WebViewModel, keepingCurrent: Bool, refreshControl: Bool) -> NavigationTransition {
        let nc = rootViewController
        if !keepingCurrent {
            nc.popViewController(animated: false)
        }
        let topVc = nc.visibleViewController as? WebViewController

        let vc = WebViewController(
            viewModel: vm,
            backButtonLabel: topVc?.documentTitle ?? backButtonLabel,
            accessToken: apiWrapper.accessService.accessToken ?? "",
            version: version,
            refreshControl: refreshControl,
            webViewOptions: webViewOptions,
            paymentWebViewSecurity: paymentWebViewSecurity
        )

        return .push(vc)
    }
}
