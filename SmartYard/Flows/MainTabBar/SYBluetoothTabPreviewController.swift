//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.

import UIKit
import XCoordinator

enum SYBluetoothHomeAction {
    static let accessibilityIdentifier = "bluetooth.homeOpeningAction"
    static var title: String { L10n.Settings.BluetoothKey.homeOpeningAction }
    static var image: UIImage? { UIImage(named: "BluetoothKeyMenuIcon")?.withRenderingMode(.alwaysTemplate) }

    static func makeAccessoryButton(action: UIAction) -> UIButton {
        var appearance = UIButton.Configuration.plain()
        appearance.title = title
        appearance.image = image
        appearance.imagePadding = 8
        appearance.baseForegroundColor = .SmartYard.semiBlack
        appearance.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var attributes = incoming
            attributes.font = UIFont.SourceSansPro.semibold(size: 16)
            return attributes
        }
        let button = UIButton(configuration: appearance, primaryAction: action)
        button.accessibilityIdentifier = accessibilityIdentifier
        return button
    }
}

@available(iOS 27.0, *)
private final class SYBluetoothTabPreviewDelegate: TabBarAnimationDelegate {
    let shortcut: UITab
    var openBluetooth: (() -> Void)?

    init(shortcut: UITab) {
        self.shortcut = shortcut
        super.init()
    }

    @objc func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        guard tab === shortcut else { return true }
        DispatchQueue.main.async { [weak self] in self?.openBluetooth?() }
        return false
    }
}

@available(iOS 27.0, *)
final class SYBluetoothTabPreviewController: UITabBarController {
    private let shortcutTab: UITab
    private let previewDelegate: SYBluetoothTabPreviewDelegate
    private var navigationControllers: [UIViewController]?
    private var navigationTabs: [UITab] = []
    private var showsShortcut = false

    var openBluetooth: (() -> Void)? {
        get { previewDelegate.openBluetooth }
        set { previewDelegate.openBluetooth = newValue }
    }

    init() {
        let shortcut = UITab(
            title: SYBluetoothHomeAction.title,
            image: SYBluetoothHomeAction.image,
            identifier: "bluetooth.open"
        ) { _ in UIViewController() }
        shortcut.accessibilityIdentifier = SYBluetoothHomeAction.accessibilityIdentifier
        shortcutTab = shortcut
        previewDelegate = SYBluetoothTabPreviewDelegate(shortcut: shortcut)
        super.init(nibName: nil, bundle: nil)
        delegate = previewDelegate
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // XCoordinator still routes through the legacy view-controller API.
    override var viewControllers: [UIViewController]? {
        get { navigationControllers }
        set { setViewControllers(newValue, animated: false) }
    }

    override var selectedViewController: UIViewController? {
        get { selectedTab?.viewController }
        set { selectedTab = navigationTabs.first { $0.viewController === newValue } }
    }

    override var selectedIndex: Int {
        get { navigationTabs.firstIndex { $0 === selectedTab } ?? NSNotFound }
        set { selectedTab = navigationTabs[safe: newValue] }
    }

    override func setViewControllers(_ viewControllers: [UIViewController]?, animated: Bool) {
        navigationControllers = viewControllers
        navigationTabs = (viewControllers ?? []).map { controller in
            if let tab = navigationTabs.first(where: { $0.viewController === controller }) { return tab }
            let item = controller.tabBarItem
            let tab = UITab(
                title: item?.title ?? "",
                image: item?.image,
                identifier: "navigation-\(ObjectIdentifier(controller))"
            ) { _ in controller }
            tab.selectedImage = item?.selectedImage
            return tab
        }
        applyTabs(animated: animated)
    }

    func setShortcutVisible(_ isVisible: Bool) {
        guard showsShortcut != isVisible else { return }
        showsShortcut = isVisible
        applyTabs(animated: true)
    }

    func updateImages(for controller: UIViewController?) {
        guard let controller, let tab = navigationTabs.first(where: { $0.viewController === controller }) else { return }
        tab.image = controller.tabBarItem.image
        tab.selectedImage = controller.tabBarItem.selectedImage
    }

    private func applyTabs(animated: Bool) {
        let selection = selectedTab
        performBatchUpdates {
            let includesShortcut = showsShortcut && !navigationTabs.isEmpty
            setTabs(includesShortcut ? navigationTabs + [shortcutTab] : navigationTabs, animated: animated)
            setProminentTabIdentifier(includesShortcut ? shortcutTab.identifier : nil, animated: animated)
            if let selection, navigationTabs.contains(where: { $0 === selection }), selectedTab !== selection {
                selectedTab = selection
            }
        }
    }
}
