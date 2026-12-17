//
//  SceneDelegate.swift
//  SmartYard
//
//  Created by Александр Попов on 05.10.2026.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    private weak var appDelegate: AppDelegate?
    private let quickActionsService = QuickActionsService()
    private var pendingUserActivities: [NSUserActivity] = []

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard session.role == .windowApplication,
              let windowScene = scene as? UIWindowScene,
              let appDelegate = UIApplication.shared.delegate as? AppDelegate else {
            return
        }

        self.appDelegate = appDelegate
        let window = UIWindow(windowScene: windowScene)
        self.window = window
        window.tintColor = UIColor.SmartYard.blue
        window.tintAdjustmentMode = .dimmed

        if Constants.isDarkModeEnabled {
            ThemeManager.shared.applySavedTheme()
        } else {
            ThemeManager.shared.setTheme(.light)
        }
        window.overrideUserInterfaceStyle = ThemeManager.shared.currentTheme.value

        appDelegate.appCoordinator.connect(to: window)
        pendingUserActivities = Array(connectionOptions.userActivities)
        if let shortcutItem = connectionOptions.shortcutItem {
            quickActionsService.storePendingShortcutItem(shortcutItem)
        }

        NotificationCenter.default.removeObserver(self, name: .init("UserLoggedOut"), object: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleUserLoggedOut),
            name: .init("UserLoggedOut"),
            object: nil
        )
        quickActionsService.updateShortcutItems(for: UIApplication.shared)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        guard let appDelegate else { return }
        appDelegate.logLifecycleEvent(AppAnalyticsEvent.appBecameActive)
        let appCoordinator = appDelegate.appCoordinator
        appCoordinator.syncBadgeNumber()
        appCoordinator.markAllMessagesAsDelivered()

        VPNBannerHelper.showIfNeeded()

        let userActivities = pendingUserActivities
        pendingUserActivities.removeAll()
        userActivities.forEach { handle($0) }

        quickActionsService.updateShortcutItems(for: UIApplication.shared)
        quickActionsService.processPendingShortcutIfNeeded { [weak self] shortcutType in
            self?.openTab(for: shortcutType)
        }
        appCoordinator.presentPendingParanoidPushIfNeeded()
        appCoordinator.presentWhatsNewIfNeeded()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        quickActionsService.updateShortcutItems(for: UIApplication.shared)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        appDelegate?.logLifecycleEvent(AppAnalyticsEvent.appEnteredBackground)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        guard let window else { return }
        appDelegate?.appCoordinator.disconnect(from: window)
        window.isHidden = true
        window.rootViewController = nil
        self.window = nil
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(
            quickActionsService.handle(shortcutItem) { [weak self] shortcutType in
                self?.openTab(for: shortcutType)
            }
        )
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        handle(userActivity)
    }

    private func handle(_ userActivity: NSUserActivity) {
        switch userActivity.activityType {
        case "INStartVideoCallIntent":
            NotificationCenter.default.post(name: .videoRequestedByCallKit, object: nil)
        case NSUserActivityTypeBrowsingWeb:
            let host = Bundle.main.object(forInfoDictionaryKey: "DeepLinkHost") as? String
            guard let incomingURL = userActivity.webpageURL,
                  Self.isAddressLink(incomingURL, operatorHost: host) else { return }

            appDelegate?.appCoordinator.trigger(.registerQRCode(code: incomingURL.absoluteString))
        default:
            break
        }
    }

    private static func isAddressLink(_ url: URL, operatorHost: String?) -> Bool {
        guard let operatorHost, !operatorHost.isEmpty,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.host?.lowercased() == operatorHost.lowercased(),
              components.user == nil, components.password == nil,
              components.port == nil || components.port == 443,
              components.query == nil, components.fragment == nil else { return false }

        // registerQR extracts the code from the end of the complete URL.
        return components.percentEncodedPath.range(of: "^/-/[A-Za-z0-9-]+$", options: .regularExpression) != nil
    }

    private func openTab(for shortcutType: AppShortcutType) {
        guard let appCoordinator = appDelegate?.appCoordinator else { return }
        switch shortcutType {
        case .firstAddressCameras:
            appCoordinator.openFirstAddressCameras()
        case .firstAddressEvents:
            appCoordinator.openFirstAddressEvents()
        case .firstAddressAccess:
            appCoordinator.openFirstAddressAccess()
        case .payments:
            appCoordinator.openPaymentsTab()
        case .settings:
            appCoordinator.openSettingsTab()
        }
    }

    @objc private func handleUserLoggedOut() {
        quickActionsService.updateShortcutItems(for: UIApplication.shared)
    }
}
