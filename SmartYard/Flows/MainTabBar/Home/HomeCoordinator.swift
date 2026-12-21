//
//  HomeCoordinator.swift
//  SmartYard
//
//  Created by admin on 06/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import XCoordinator
import RxSwift
import RxCocoa
import SmartYardVideoPlayer

enum HomeRoute: Route {
    
    case main
    case alert(title: String, message: String?)
    case dialog(title: String, message: String?, actions: [UIAlertAction])
    case share(items: [Any])
    case appSettings(title: String, message: String?)
    case inputContract(isManualTrigger: Bool)
    case inputAddress
    case availableServices(address: String, services: [APIServiceModel])
    case unavailableServices(address: String)
    case confirmAddress(address: String)
    case back
    case dismiss
    case restorePassword(contractNum: String?)
    case pinCode(contractNum: String, selectedRestoreMethod: RestoreMethod)
    case qrCodeScan(delegate: QRCodeScanViewModelDelegate)
    case serviceSoonAvailable(issue: APIIssueConnect)
    case cameraContainer(address: String, cameras: [CameraObject], selectedCamera: CameraObject)
    case onlineFullscreen(
        cameras: [CameraObject],
        selectedIndex: Int,
        accessActions: [Int: OnlineFullscreenAccessAction],
        onDismiss: ((Int) -> Void)?
    )
    case yardCamerasMap(houseId: String, address: String, cameras: [CameraObject]?)
    case yardCamerasList(houseId: String, address: String, tree: CamerasTree, path: [Int])
    case playArchiveVideo(camera: CameraObject, date: Date, availableRanges: [APIArchiveRange], initialPosition: Date? = nil)
    case motionEventArchive(houseId: String, cameraId: CameraID, date: Date)
    case history(houseId: String, address: String)
    case storyWebPopup(url: URL)
    case storyWebView(url: URL)
    case extensionWebView(
        content: String,
        baseURL: String,
        version: Int,
        webViewOptions: APIExtension.WebViewOptions?
    )
}

final class HomeCoordinator: NavigationCoordinator<HomeRoute>, HasDisposeBag {
    
    private let apiWrapper: APIWrapper
    private let accessService: AccessService
    private let pushNotificationService: PushNotificationService
    private let issueService: IssueService
    private let permissionService: PermissionService
    private let alertService: AlertService
    private let logoutHelper: LogoutHelper
    private let offlineAddressListDataSource: OfflineAddressListDataSource
    private let networkStateProvider: NetworkStateProviding
    private let addressesVisibilityChanged: (Bool) -> Void
    private lazy var motionEventArchiveOpener = MotionEventArchiveOpener(apiWrapper: apiWrapper)

    init(
        apiWrapper: APIWrapper,
        pushNotificationService: PushNotificationService,
        accessService: AccessService,
        issueService: IssueService,
        permissionService: PermissionService,
        alertService: AlertService,
        logoutHelper: LogoutHelper,
        offlineAddressListDataSource: OfflineAddressListDataSource,
        networkStateProvider: NetworkStateProviding,
        addressesVisibilityChanged: @escaping (Bool) -> Void
    ) {
        self.apiWrapper = apiWrapper
        self.pushNotificationService = pushNotificationService
        self.accessService = accessService
        self.issueService = issueService
        self.permissionService = permissionService
        self.alertService = alertService
        self.logoutHelper = logoutHelper
        self.offlineAddressListDataSource = offlineAddressListDataSource
        self.networkStateProvider = networkStateProvider
        self.addressesVisibilityChanged = addressesVisibilityChanged

        super.init(initialRoute: .main)
        
        rootViewController.setNavigationBarHidden(true, animated: false)
        
        subscribeToNewAddressNotifications()
    }
    
    override func prepareTransition(for route: HomeRoute) -> NavigationTransition {
        makeTransition(for: route)
    }

    private func subscribeToNewAddressNotifications() {
        NotificationCenter.default.rx.notification(.addressAdded)
            .asDriverOnErrorJustComplete()
            .mapToVoid()
            .drive(
                onNext: { [weak self] in
                    guard let self = self else {
                        return
                    }

                    // MARK: Если в стеке уже есть AddressesListViewController - ничего делать не надо
                    guard !(self.rootViewController.viewControllers.contains {
                        $0 is AddressesListViewController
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

private extension HomeCoordinator {
    func makeOnlineCameraViewModels(from cameras: [CameraObject]) -> [CameraViewModel] {
        cameras.enumerated().map { index, camera in
            let url = URL(string: camera.baseURLString)!
            var videos: [SYPlayerResourceVideo] = []

            if let whepURL = camera.whepURL {
                videos.append(SYPlayerResourceVideo(whepEndpointURL: whepURL))
            }
            videos.append(SYPlayerResourceVideo(url: url))

            return CameraViewModel(
                identity: "\(index)_\(camera.id)",
                id: index,
                number: camera.cameraNumber,
                resource: SYPlayerResource(
                    videos: videos,
                    previewImage: URL(string: camera.previewURL),
                    name: camera.name,
                    videoType: .online,
                    hasSound: camera.hasSound
                ),
                isMuted: !camera.hasSound
            )
        }
    }
}

private extension HomeCoordinator {
    // swiftlint:disable:next function_body_length cyclomatic_complexity
    func makeTransition(for route: HomeRoute) -> NavigationTransition {
        switch route {
        case .main:
            let vm = AddressesListViewModel(
                apiWrapper: apiWrapper,
                permissionService: permissionService,
                pushNotificationService: pushNotificationService,
                accessService: accessService,
                alertService: alertService,
                logoutHelper: logoutHelper,
                router: weakRouter,
                offlineAddressListDataSource: offlineAddressListDataSource,
                networkStateProvider: networkStateProvider
            )
            
            let vc = AddressesListViewController(viewModel: vm)
            vc.onVisibilityChanged = addressesVisibilityChanged
            return .set([vc])
            
        case let .alert(title, message):
            return .alertTransition(title: title, message: message)
            
        case let .dialog(title, message, actions):
            return .dialogTransition(title: title, message: message, actions: actions)
            
        case let .share(items):
            return .shareTransition(items: items)

        case let .appSettings(title, message):
            return .appSettingsTransition(title: title, message: message)
            
        case let .inputContract(isManualTrigger):
            let vm = AuthByContractNumViewModel(
                router: weakRouter,
                issueService: issueService,
                apiWrapper: apiWrapper,
                logoutHelper: logoutHelper,
                alertService: alertService
            )
            
            let vc = AuthByContractNumViewController(viewModel: vm, isShowingManual: isManualTrigger)
            
            let transition: NavigationTransition = {
                guard isManualTrigger else {
                    return .set([vc], animation: .fade)
                }
                
                if (rootViewController.viewControllers.contains { $0 is AuthByContractNumViewController }) {
                    return .none()
                } else {
                    return .push(vc)
                }
            }()
            
            return transition
            
        case .inputAddress:
            let vm = InputAddressViewModel(
                router: weakRouter,
                apiWrapper: apiWrapper,
                permissionService: permissionService,
                logoutHelper: logoutHelper,
                alertService: alertService
            )
            
            let vc = InputAddressViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .availableServices(address, services):
            let vm = AvailableServicesViewModel(
                router: weakRouter,
                apiWrapper: apiWrapper,
                issueService: issueService,
                address: address,
                services: services
            )
            
            let vc = AvailableServicesViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .unavailableServices(address):
            let vm = ServicesActivationRequestViewModel(
                router: weakRouter,
                apiWrapper: apiWrapper,
                issueService: issueService,
                address: address
            )
            
            let vc = ServicesActivationRequestViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .confirmAddress(address):
            let vm = AddressConfirmationViewModel(
                router: weakRouter,
                apiWrapper: apiWrapper,
                issueService: issueService,
                address: address
            )
            
            let vc = AddressConfirmationViewController(viewModel: vm)
            
            return .push(vc)
        
        case .back:
            return .pop(animation: .default)
            
        case .dismiss:
            return .dismiss()
            
        case let .restorePassword(contractNum):
            let vm = RestorePasswordViewModel(
                apiWrapper: apiWrapper,
                logoutHelper: logoutHelper,
                alertService: alertService,
                router: weakRouter
            )
            
            let vc = RestorePasswordViewController(viewModel: vm, preloadedContractNumber: contractNum)
            
            return .push(vc)
            
        case let .pinCode(contractNum, restoreMethod):
            let vm = PassConfirmationPinViewModel(
                apiWrapper: apiWrapper,
                logoutHelper: logoutHelper,
                alertService: alertService,
                router: weakRouter,
                contractNum: contractNum,
                selectedRestoreMethod: restoreMethod
            )
            
            let vc = PassConfirmationPinViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .qrCodeScan(delegate):
            let vm = QRCodeScanViewModel(router: weakRouter, delegate: delegate)
            
            let vc = QRCodeScanViewController(viewModel: vm)
            vc.hidesBottomBarWhenPushed = true
            
            return .push(vc)
            
        case let .serviceSoonAvailable(issue):
            let vm = ServiceSoonAvailableViewModel(
                router: weakRouter,
                apiWrapper: apiWrapper,
                issueService: issueService,
                permissionService: permissionService,
                logoutHelper: logoutHelper,
                alertService: alertService,
                issue: issue
            )
            
            let vc = ServiceSoonAvailableViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .yardCamerasMap(houseId, address, cameras):
            let vm = YardMapViewModel(
                apiWrapper: apiWrapper,
                houseId: houseId,
                address: address,
                router: weakRouter,
                cameras: cameras
            )
            let vc = YardMapViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .yardCamerasList(houseId, address, tree, path):
            let vm = CamerasListViewModel(
                apiWrapper: apiWrapper,
                accessService: accessService,
                router: weakRouter,
                houseId: houseId,
                address: address,
                tree: tree,
                path: path,
                networkStateProvider: networkStateProvider
            )
            let vc = CamerasListViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .cameraContainer(address, cameras, selectedCamera):
            let vm = SelectCameraContainerViewModel(
                apiWrapper: apiWrapper,
                address: address,
                cameras: cameras,
                selectedCamera: selectedCamera,
                router: weakRouter
            )

            let onlineVM = OnlinePageViewModel()
            let onlineVC = OnlinePageViewController(viewModel: onlineVM)
            onlineVC.loadViewIfNeeded()

            let archiveVC = ArchivePageViewController(apiWrapper: apiWrapper)
            archiveVC.loadViewIfNeeded()

            let vc = SelectCameraContainerViewController(
                onlinePage: onlineVC,
                archivePage: archiveVC,
                viewModel: vm
            )
            
            return .push(vc)

        case let .onlineFullscreen(cameras, selectedIndex, accessActions, onDismiss):
            let camerasByPlaybackId = Dictionary(
                uniqueKeysWithValues: cameras.enumerated().map { ($0.offset, $0.element) }
            )
            let iceServers = [
                accessService.stunUrl,
                "stun:stun.l.google.com:19302"
            ]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            let provider = CameraStreamProvider(
                camerasById: camerasByPlaybackId,
                ttl: 120,
                transportPolicy: .webRTCPreferred,
                iceServers: iceServers
            )
            let playback = OnlinePlaybackCoordinator(provider: provider)
            let cameraViewModels = makeOnlineCameraViewModels(from: cameras)

            playback.updateCameraOrder(cameraViewModels.map(\.id))
            playback.setMode(.fullscreen)

            let vc = OnlineFullscreenViewController(
                cameras: cameraViewModels,
                initialIndex: selectedIndex,
                playback: playback,
                accessActions: accessActions,
                onDismiss: { index in
                    onDismiss?(index)
                    playback.stopHard()
                }
            )
            vc.modalPresentationStyle = .overFullScreen

            return .present(vc)
            
        case let .playArchiveVideo(camera, date, availableRanges, initialPosition):
            let vm = PlayArchiveVideoViewModel(
                apiWrapper: apiWrapper,
                camera: camera,
                date: date,
                availableRanges: availableRanges,
                initialPosition: initialPosition,
                router: weakRouter
            )
            
            let vc = PlayArchiveVideoViewController(viewModel: vm)
            
            return .push(vc)
            
        case let .motionEventArchive(houseId, cameraId, date):
            motionEventArchiveOpener.open(houseId: houseId, cameraId: cameraId, date: date) { [weak self] route in
                self?.trigger(route)
            }
            return .none()
            
        case let .history(houseId, address):
            
            let coordinator = HistoryCoordinator(
                rootVC: rootViewController,
                apiWrapper: apiWrapper,
                pushNotificationService: pushNotificationService,
                accessService: accessService,
                issueService: issueService,
                permissionService: permissionService,
                alertService: alertService,
                logoutHelper: logoutHelper,
                houseId: houseId,
                address: address
            )
            
            addChild(coordinator)
            return .none()

        case .storyWebPopup(let url):
            let coordinator = WebViewCoordinator(
                rootVC: rootViewController,
                apiWrapper: apiWrapper,
                networkStateProvider: networkStateProvider,
                popupUrl: url,
                version: 2
            )

            addChild(coordinator)
            return .none()

        case .storyWebView(let url):
            let coordinator = WebViewCoordinator(
                rootVC: rootViewController,
                apiWrapper: apiWrapper,
                networkStateProvider: networkStateProvider,
                url: url,
                backButtonLabel: L10n.Common.back,
                push: true,
                version: 2
            )

            addChild(coordinator)
            return .none()

        case let .extensionWebView(content, baseURL, version, webViewOptions):
            let coordinator = WebViewCoordinator(
                rootVC: rootViewController,
                apiWrapper: apiWrapper,
                networkStateProvider: networkStateProvider,
                content: content,
                baseURL: baseURL,
                backButtonLabel: L10n.Common.back,
                push: true,
                version: version,
                webViewOptions: webViewOptions
            )

            addChild(coordinator)
            return .none()
        }
    }
}
