//
//  AppDelegate.swift
//  SmartYard
//
//  Created by admin on 28/01/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import FirebaseCore
import FirebaseMessaging
import PushKit
import MapboxMaps
import NotificationBannerSwift
import RxCocoa

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    let appCoordinator: AppCoordinator
    private let telemetryService: AppTelemetryServicing
    private let appLaunchStateStore = AppLaunchStateStore()

    override init() {
        telemetryService = AppTelemetryService.shared
        let dependencies = DefaultAppDependencies(
            telemetryService: telemetryService
        )
        appCoordinator = AppCoordinator(dependencies: dependencies)
        super.init()
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        URLSession.rx.shouldLogRequest = { _ in false }
        _ = SharedWebKit.warmWebView

#if DEBUG
        ParanoidFeatureChecks.run()
#endif

        let launchState = appLaunchStateStore.registerLaunch()
        configureFirebase(for: application)
        WhatsNewPresentationStore.prepareForLaunch(
            isFirstAppLaunch: launchState.isFirstLaunch
        )
        logAppOpened(isFirstLaunch: launchState.isFirstLaunch)

        configureImageCache()

        configureVoIPNotifications()
        
        // MARK: подключаем MapBox
        
        MapboxOptions.accessToken = Constants.mapBoxPublicKey
        
        PlayerThemeManager.shared.logs = true
        PlayerThemeManager.shared.applyToSharedPlayerConfig()

        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        guard let root = window?.rootViewController, let topVc = root.topViewController else {
            return .portrait
        }
        
        if topVc is OnboardingViewController, UIDevice.current.userInterfaceIdiom == .pad,
           !topVc.isBeingDismissed {
            return .all
        }

        if topVc is FullscreenPlayerViewController || topVc is OnlineFullscreenViewController,
            !topVc.isBeingDismissed {
            return .allButUpsideDown
        } else if topVc is IncomingCallLandscapeViewController,
            !topVc.isBeingDismissed {
            return .landscape
        }

        let topScreen = root.topViewController(includingPresented: false)
        let supportsPadRotation = topScreen is FacesSettingsViewController
            || topScreen is SelectProviderViewController
            || topScreen is InputPhoneNumberViewController
            || topScreen is PinCodeViewController
            || topScreen is OutgoingCallViewController
            || topScreen is UserNameViewController
        return UIDevice.current.userInterfaceIdiom == .pad && supportsPadRotation ? .all : .portrait
    }

    func applicationWillTerminate(_ application: UIApplication) {
        UserDefaults.standard.synchronize()
    }

    private func logAppOpened(isFirstLaunch: Bool) {
        logLifecycleEvent(AppAnalyticsEvent.appOpened)

        guard isFirstLaunch else {
            return
        }

        logLifecycleEvent(AppAnalyticsEvent.appFirstOpened)
    }

    func logLifecycleEvent(
        _ eventFactory: (String, String, String) -> AnalyticsEvent
    ) {
        AppAnalytics.log(
            eventFactory(
                AnalyticsAppMetadata.appVersion,
                AnalyticsAppMetadata.buildNumber,
                AnalyticsAppMetadata.environment
            )
        )
    }
}

// MARK: Push Notifications

extension AppDelegate: MessagingDelegate {
    
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Logger.logDebug("PUSH NOTIFICATIONS / Firebase registration token: \(String(describing: fcmToken))")
        
        appCoordinator.updateFCMToken()
    }
    
    private func configureFirebase(for application: UIApplication) {
        FirebaseApp.configure()
        telemetryService.configureCrashlytics()
        appCoordinator.setCrashlyticsUserID()
        appCoordinator.setAnalyticsOperatorID()
        
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self
        
        let authOptions: UNAuthorizationOptions = [.alert, .badge, .sound]
        logPushPermissionRequested()
        UNUserNotificationCenter.current().requestAuthorization(options: authOptions) { granted, error in
            self.logPushPermissionResult(granted: granted, error: error)
        }
        
        application.registerForRemoteNotifications()
        
        // MARK: Регистрация действий для Rich Push Notification
        
        let openAction = UNNotificationAction(
            identifier: "OPEN_ACTION",
            title: L10n.Common.`open`,
            options: []
        )
        
        let ignoreAction = UNNotificationAction(
            identifier: "IGNORE_ACTION",
            title: L10n.Common.ignore,
            options: []
        )
        
        // Define the notification type
        let incomingDoorCallCategory = UNNotificationCategory(
            identifier: "INCOMING_DOOR_CALL",
            actions: [openAction, ignoreAction],
            intentIdentifiers: [],
            hiddenPreviewsBodyPlaceholder: "",
            options: .customDismissAction
          )
        
        // Register the notification type.
        let notificationCenter = UNUserNotificationCenter.current()
        notificationCenter.setNotificationCategories([incomingDoorCallCategory])
    }
    
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    
    // MARK: Чтобы отображались пуши, если приложение в данный момент активно (в foreground)
    
    // swiftlint:disable:next function_body_length
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        let pushType = pushType(from: userInfo)
        logPushReceived(pushType: pushType)
        
        Logger.logDebug("PUSH NOTIFICATIONS / User Info: \(userInfo.jsonString() ?? "\(userInfo)")")
        
        // MARK: если в push-сообщении есть адрес backend-сервера, то обновляем его.
        if let backendURL = userInfo["baseUrl"] as? String {
            appCoordinator.updateBackendURL(backendURL)
        }

        if appCoordinator.processParanoidPush(
            userInfo: userInfo,
            notificationTitle: notification.request.content.title,
            notificationBody: notification.request.content.body
        ) {
            completionHandler([])
            return
        }

        if MotionPushPayload(userInfo: userInfo) != nil {
            completionHandler([.alert, .badge, .sound])
            return
        }
        
        // MARK: Если пришел входящий звонок - переходим на экран входящего звонка, но не показываем пуш
        
        if let callPayload = CallPayload(pushNotificationPayload: userInfo, useCallKit: false) {
            appCoordinator.processIncomingCallRequest(callPayload: callPayload, useCallKit: false)
            completionHandler([])
            return
        }
        
        // MARK: Если есть messageId - помечаем сообщение как доставленное
        
        if let messageId = userInfo["messageId"] as? String {
            appCoordinator.markMessagesAsDelivered(messageIds: [messageId])
        }
        
        // MARK: Проверяем, есть ли у уведомления тип действия. Если нет - то в принципе ничего не делаем
        
        guard let rawAction = userInfo["action"] as? String,
            let action = MessageType(rawValue: rawAction) else {
            reportDebugInfo(userInfo)
            completionHandler([.alert, .badge, .sound])
            return
        }
        
        let initialDecision = MessagePushRoutingPolicy.foreground(
            action: action,
            isChatVisible: false
        )
        performMessagePushEffects(initialDecision.effects)

        // NotificationCenter observers are synchronous. Preserve the existing order by
        // checking the visible chat only after delivering the chat update events.
        let decision = action == .chat
            ? MessagePushRoutingPolicy.foreground(
                action: action,
                isChatVisible: appCoordinator.selectedTabPresentable?.router(
                    for: ChatRoute.main
                ) != nil
            )
            : initialDecision

        completionHandler(
            decision.shouldPresentSystemNotification ? [.alert, .badge, .sound] : []
        )
    }
    
    // MARK: Чтобы при нажатии на пуш происходило какое-то действие
    // (в т.ч. обработка  push, когда приложение в background)
    
    // swiftlint:disable:next function_body_length
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let pushType = pushType(from: userInfo)

        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier:
            logPushOpened(pushType: pushType)
        case UNNotificationDismissActionIdentifier:
            break
        default:
            logPushActionTapped(pushType: pushType)
        }
        
        // MARK: если в push-сообщении есть адрес backend-сервера, то обновляем его.
        if let backendURL = userInfo["baseUrl"] as? String {
            appCoordinator.updateBackendURL(backendURL)
        }

        if appCoordinator.processParanoidPush(
            userInfo: userInfo,
            notificationTitle: response.notification.request.content.title,
            notificationBody: response.notification.request.content.body
        ) {
            completionHandler()
            return
        }

        if let motionPayload = MotionPushPayload(userInfo: userInfo) {
            appCoordinator.openMotionEvent(motionPayload)
            completionHandler()
            return
        }
        
        // MARK: Если нажали на уведомление о входящем звонке - процессим запрос
        
        if let callPayload = CallPayload(
            pushNotificationPayload: userInfo,
            useCallKit: false
        ) {
            handleCallNotification(
                callPayload,
                actionIdentifier: response.actionIdentifier,
                completionHandler: completionHandler
            )
            return
        }
        
        // MARK: Если есть messageId - помечаем сообщение как доставленное. Лучше два раза, чем ни разу
        
        if let messageId = userInfo["messageId"] as? String {
            appCoordinator.markMessagesAsDelivered(messageIds: [messageId])
        }
        
        // MARK: Если в уведомлении нет никакого действия, то ничего не делаем
        
        guard let rawAction = userInfo["action"] as? String,
            let action = MessageType(rawValue: rawAction) else {
            reportDebugInfo(userInfo)
            logPushOpenFailed(pushType: pushType, errorCode: "unknown_push_action")
            completionHandler()
            return
        }
        
        let decision = MessagePushRoutingPolicy.opened(action: action)
        openMessagePushDestination(decision.destination)
        performMessagePushEffects(decision.effects)
        
        completionHandler()
    }

    private func handleCallNotification(
        _ callPayload: CallPayload,
        actionIdentifier: String,
        completionHandler: @escaping () -> Void
    ) {
        guard actionIdentifier != UNNotificationDismissActionIdentifier else { return }
        let isDefaultAction = actionIdentifier == UNNotificationDefaultActionIdentifier
        appCoordinator.processIncomingCallRequest(
            callPayload: callPayload,
            useCallKit: false,
            actionIdentifier: actionIdentifier,
            completionHandler: isDefaultAction ? nil : completionHandler
        )
        if isDefaultAction {
            completionHandler()
        }
    }

    private func openMessagePushDestination(_ destination: MessagePushDestination) {
        switch destination {
        case .notifications:
            appCoordinator.openNotificationsTab()
        case .chat:
            appCoordinator.openChatTab()
        }
    }

    private func performMessagePushEffects(_ effects: [MessagePushEffect]) {
        effects.forEach { effect in
            switch effect {
            case .refreshInbox:
                NotificationCenter.default.post(name: .newInboxMessageReceived, object: nil)
            case .markInboxUnread:
                NotificationCenter.default.post(name: .unreadInboxMessagesAvailable, object: nil)
            case .refreshChat:
                NotificationCenter.default.post(name: .newChatMessageReceived, object: nil)
            case .markChatUnread:
                NotificationCenter.default.post(name: .unreadChatMessagesAvailable, object: nil)
            case .addressAdded:
                NotificationCenter.default.post(name: .addressAdded, object: nil)
            case .paymentCompleted:
                NotificationCenter.default.post(name: .paymentCompleted, object: nil)
            case .logPaymentSuccess:
                logPaymentPushSuccess()
            case .logPaymentFailure:
                logPaymentPushFailed()
            }
        }
    }
    
    fileprivate func reportDebugInfo(_ userInfo: [AnyHashable: Any]) {
        telemetryService.log("UserInfo isn't mapped into CallPayload and hasn't action.")
        let userInfoAsString = String(describing: userInfo) // на случай, если не получится представить в виде JSON
        telemetryService.log("UserInfo=\(userInfo.jsonString() ?? userInfoAsString)")
        telemetryService.record(error: NSError.APIWrapperError.baseResponseMappingError)
    }

    private func pushType(from userInfo: [AnyHashable: Any]) -> String {
        if ParanoidPushPayload.isParanoidAction(userInfo) {
            return "paranoid"
        }

        if CallPayload(pushNotificationPayload: userInfo, useCallKit: false) != nil {
            return "call"
        }

        if MotionPushPayload(userInfo: userInfo) != nil {
            return "event"
        }

        guard let rawAction = userInfo["action"] as? String,
            let action = MessageType(rawValue: rawAction) else {
            return AnalyticsValue.unknown
        }

        switch action {
        case .inbox, .videoReady:
            return "event"
        case .paySuccess, .payError:
            return "payment"
        case .chat, .newAddress:
            return "service"
        }
    }

    private func logPushPermissionRequested() {
        AppAnalytics.log(AppAnalyticsEvent.pushPermissionRequested(source: "app_launch"))
    }

    private func logPushPermissionResult(granted: Bool, error: Error?) {
        AppAnalytics.log(
            granted
                ? AppAnalyticsEvent.pushPermissionGranted(source: "app_launch")
                : AppAnalyticsEvent.pushPermissionDenied(source: "app_launch")
        )

        if let error = error {
            AppAnalytics.logError(
                scenario: "push_permission",
                screen: "app",
                errorCode: AnalyticsError.code(from: error),
                safeMessage: AnalyticsError.safeMessage(from: error)
            )
        }
    }

    private func logPushReceived(pushType: String) {
        AppAnalytics.log(AppAnalyticsEvent.pushReceived(pushType: pushType, source: "foreground"))
    }

    private func logPushOpened(pushType: String) {
        AppAnalytics.log(AppAnalyticsEvent.pushOpened(pushType: pushType, source: "notification"))
    }

    private func logPushActionTapped(pushType: String) {
        AppAnalytics.log(AppAnalyticsEvent.pushActionTapped(pushType: pushType, source: "notification"))
    }

    private func logPushOpenFailed(pushType: String, errorCode: String?) {
        AppAnalytics.log(
            AppAnalyticsEvent.pushOpenFailed(
                pushType: pushType,
                source: "notification",
                errorCode: errorCode
            )
        )
    }

    private func logPaymentPushSuccess() {
        AppAnalytics.log(
            AppAnalyticsEvent.paymentSuccess(
                paymentType: "external",
                amountRange: nil,
                source: "push"
            )
        )
    }

    private func logPaymentPushFailed() {
        AppAnalytics.log(
            AppAnalyticsEvent.paymentFailed(
                paymentType: "external",
                amountRange: nil,
                source: "push",
                errorCode: "payment_push_error"
            )
        )
    }
    
}

// MARK: VoIP Notifications

extension AppDelegate: PKPushRegistryDelegate {
    
    func pushRegistry(
        _ registry: PKPushRegistry,
        didUpdate pushCredentials: PKPushCredentials,
        for type: PKPushType
    ) {
        let token = pushCredentials.token
            .map { String(format: "%02.2hhx", $0) }
            .joined()
        
        Logger.logDebug("GOT NEW TOKEN \(token)")
        
        appCoordinator.setVoipToken(token)
    }
    
    func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        Logger.logDebug("VOIP NOTIFICATIONS / Payload: \(payload.dictionaryPayload)")
        
        guard let data = payload.dictionaryPayload["data"] as? [AnyHashable: Any],
            let callPayload = CallPayload(pushNotificationPayload: data, useCallKit: true) else {
                appCoordinator.reportInvalidCall(callKitCompletion: completion)
            completion()
            return
        }
        
        // если в push-сообщении есть адрес backend-сервера, то обновляем его.
        if let backendURL = data["baseUrl"] as? String {
            appCoordinator.updateBackendURL(backendURL)
        }
        
        appCoordinator.processIncomingCallRequest(
            callPayload: callPayload,
            useCallKit: true,
            callKitCompletion: completion
        )
        
    }
    
    private func configureVoIPNotifications() {
        let registry = PKPushRegistry(queue: DispatchQueue.main)
        registry.delegate = self
        registry.desiredPushTypes = [.voIP]
    }
    
}

public let imagesCache = NSCache<NSString, UIImage>()
