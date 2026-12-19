//
//  MainMenuViewModel.swift
//  SmartYard
//
//  Created by Александр Васильев on 06.01.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import XCoordinator
import RxSwift
import RxCocoa
import UIKit

final class MainMenuViewModel: BaseViewModel {
    private let apiWrapper: APIWrapper
    private let accessService: AccessService
    private let networkStateProvider: NetworkStateProviding
    private let router: WeakRouter<MainMenuRoute>
    private let defaultItems: [MenuListItem]
    private let bottomItemTrigger = MainMenuRoute.callSupport
    
    init(
        apiWrapper: APIWrapper,
        accessService: AccessService,
        router: WeakRouter<MainMenuRoute>,
        networkStateProvider: NetworkStateProviding
    ) {
        self.apiWrapper = apiWrapper
        self.accessService = accessService
        self.router = router
        self.networkStateProvider = networkStateProvider
        defaultItems = (
            accessService.showCityCams ? [
                MenuListItem.essential(
                    label: L10n.Camera.City.publicCamerasTitle,
                    iconName: "PublicCamsMenuIcon",
                    route: .cityCams,
                    order: 100
                )
            ] : []
        ) + [
            MenuListItem.essential(
                label: L10n.Settings.Main.Address.title,
                iconName: "AddressSettingsMenuIcon",
                route: .settings,
                order: 200
            ),
            MenuListItem.essential(
                label: L10n.Settings.Common.title,
                iconName: "SettingsMenuIcon",
                route: .profile,
                order: 300
            )
        ]
    }
    
    // swiftlint:disable:next function_body_length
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
        
        let hasNetworkBecomeReachable = networkStateProvider.state
            .asDriver(onErrorDriveWith: .empty())
            .distinctUntilChanged()
            .filter { $0 == .online }
            .mapToVoid()
            .skip(1)

        // MARK: Запрос на обновление, который должен скрывать все происходящее за скелетоном
        let interactionBlockingRequestTracker = ActivityTracker()
        
        let blockingRefresh = Driver
            .merge(
                hasNetworkBecomeReachable,
                .just(())
            )
            .flatMapLatest { [weak self] _ -> Driver<GetExtensionsListResponseData?> in
                guard let self = self else {
                    return .empty()
                }
                
                return self.apiWrapper.getExtensionsList()
                    // .trackError(errorTracker)
                    .trackActivity(interactionBlockingRequestTracker)
                    .asDriver(onErrorJustReturn: nil)
            }
        
        let extensionItems = blockingRefresh
            .compactMap { $0 }
            .map { extensions in
                extensions.map { ext in
                    MenuListItem.optional(label: ext.caption, icon: ext.icon, extId: ext.extId, order: ext.order)
                }
            }
            .startWith([])

        let bluetoothKeyAvailable = Driver.merge(
            accessService.optionsUpdated.asDriverOnErrorJustComplete(),
            accessService.backendURLChanged.asDriverOnErrorJustComplete().mapToVoid(),
            accessService.bluetoothSessionChanged.asDriverOnErrorJustComplete()
        )
        .startWith(())
        .map { [accessService] _ in accessService.isBluetoothKeyAvailable }
        .distinctUntilChanged()

        let items = Driver.combineLatest(extensionItems, bluetoothKeyAvailable) { [defaultItems] extensionItems, bluetoothKeyAvailable in
            var items = defaultItems + extensionItems
            if bluetoothKeyAvailable {
                items.append(
                    .essential(
                        label: L10n.Settings.BluetoothKey.title,
                        iconName: "BluetoothKeyMenuIcon",
                        route: .bluetoothKey,
                        order: 350
                    )
                )
            }
            return items.sorted { $0.order < $1.order }
        }

        input.itemSelected
            .withLatestFrom(items) { ($0, $1) }
            .drive(
                onNext: { [weak self] args in
                    guard let self = self else {
                        return
                    }
                    
                    let (indexPath, items) = args
                    guard let item = items[safe: indexPath.row] else { return }
                    
                    switch item {
                    case .essential(label: _, iconName: _, route: let route, order: _):
                        self.router.trigger(route)
                    case .optional(label: _, icon: _, extId: let extId, order: _):
                        self.apiWrapper.getExtension(extId: extId)
                            .trackError(errorTracker)
                            .trackActivity(interactionBlockingRequestTracker)
                            .asDriverOnErrorJustComplete()
                            .drive(
                                onNext: { [weak self] ext in
                                    guard let self = self else {
                                        return
                                    }
                                    self.router.trigger(
                                        .webViewFromContent(
                                            content: ext.contentHTML,
                                            baseURL: ext.basePath,
                                            version: ext.version,
                                            webViewOptions: ext.webViewOptions
                                        )
                                    )
                                }
                            )
                            .disposed(by: self.disposeBag)
                    }
                    
                }
            )
            .disposed(by: disposeBag)
        
        input.bottomButton
            .drive(
                onNext: { [weak self] in
                    guard let self = self else {
                        return
                    }
                    
                    self.router.trigger(self.bottomItemTrigger)
                }
            )
            .disposed(by: disposeBag)
        
        return Output(
            items: items,
            shouldBlockInteraction: interactionBlockingRequestTracker.asDriver(),
            isLoading: activityTracker.asDriver()
        )
    }
    
}
extension MainMenuViewModel {
    
    struct Input {
        let itemSelected: Driver<IndexPath>
        let bottomButton: Driver<Void>
    }
    
    struct Output {
        let items: Driver<[MenuListItem]>
        let shouldBlockInteraction: Driver<Bool>
        let isLoading: Driver<Bool>
        
    }
    
}
