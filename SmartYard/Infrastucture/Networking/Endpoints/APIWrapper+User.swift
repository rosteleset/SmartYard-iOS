//
//  APIWrapper+User.swift
//  SmartYard
//
//  Created by admin on 23/03/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import BluetoothAccess
import RxCocoa
import RxMoya
import RxSwift

extension APIWrapper {
    func getBluetoothKeys() -> Single<[String]> {
        guard let token = accessService.accessToken, accessService.isBluetoothKeyAvailable,
              let serverURL = URL(string: accessService.backendURL) else {
            return .error(BluetoothKeysResponse.Failure.accessDenied)
        }

        // Do not pass this response through the debug payload logger.
        return provider.rx.request(.bluetoothKeys(token: token, backend: serverURL))
            .trackBackend(backend, internet)
            .map { try BluetoothKeysResponse.keys(status: $0.statusCode, data: $0.data) }
    }

    func getProvidersList() -> Single<APIProvidersListResult?> {
        return provider.rx
            .request(.getProvidersList, callbackQueue: .global(qos: .background))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func checkAppVersion() -> Single<APIAppVersionCheckResult?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = AppVersionRequest(accessToken: accessToken)
        
        return provider.rx
            .request(.appVersion(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func addMyPhone(login: String, password: String, comment: String?, useForNotifications: Bool?) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = AddMyPhoneRequest(
            accessToken: accessToken,
            login: login,
            password: password,
            comment: comment,
            useForNotifications: useForNotifications
        )
        
        return provider.rx
            .request(.addMyPhone(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
    
    func requestCode(userPhone: String) -> Single<RequestCodeResponseData?> {
        Single.deferred { [self] in
            let destination = CodeRequestLimiter.Destination(
                backend: accessService.backendURL,
                phone: userPhone
            )
            if let deadline = codeRequestLimiter.deadline(for: destination) {
                return .error(Self.codeLimitError(until: deadline))
            }

            let request = RequestCodeRequest(userPhone: userPhone)
            return provider.rx
                .request(.requestCode(request: request))
                .convertNoConnectionError()
                .trackBackend(backend, internet)
                .do(onSuccess: { [codeRequestLimiter] response in
                    switch response.statusCode {
                    case 429:
                        let deadline = codeRequestLimiter.recordLimit(
                            for: destination,
                            retryAfter: response.response?.value(forHTTPHeaderField: "Retry-After")
                        )
                        throw Self.codeLimitError(until: deadline)
                    case 503:
                        throw NSError.APIWrapperError.codeIsNotSuccessfulExtended(
                            code: 503,
                            message: L10n.Auth.CodeRateLimit.unavailable
                        )
                    default:
                        break
                    }
                })
                .mapAsEmptyDataInitializableResponse()
                .mapToOptional()
        }
    }

    private static func codeLimitError(until deadline: Date) -> NSError {
        let seconds = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
        let duration = String(
            format: "%02ld:%02ld",
            seconds / 60,
            seconds % 60
        )
        return NSError(
            domain: "SmartYard.CodeRequest",
            code: 429,
            userInfo: [
                NSLocalizedDescriptionKey: L10n.Auth.CodeRateLimit.message + "\n" + duration,
                CodeRequestLimiter.deadlineKey: deadline
            ]
        )
    }
    
    func registerPushToken(
        pushToken: String,
        voipToken: String?,
        clientId: String?,
        type: TokenType
    ) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        #if DEBUG
        let production = false
        #elseif RELEASE
        let production = true
        #endif
        
        let request = RegisterPushTokenRequest(
            accessToken: accessToken,
            pushToken: pushToken,
            voipToken: voipToken,
            clientId: clientId,
            production: production,
            type: type
        )
        
        return provider.rx
            .request(.registerPushToken(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
    
    func confirmCode(userPhone: String, smsCode: String) -> Single<ConfirmCodeResponseData?> {
        guard accessService.accessToken == nil else {
            return .error(NSError.APIWrapperError.alreadyLoggedInError)
        }
        
        let deviceToken = UIDevice.current.identifierForVendor?.uuidString ?? "unknown_device"
        let request = ConfirmCodeRequest(userPhone: userPhone, smsCode: smsCode, deviceToken: deviceToken)
        
        return provider.rx
            .request(.confirmCode(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .do(onSuccess: { try $0.validateLogin() })
            .mapAsDefaultResponse()
    }
    
    func checkPhone(userPhone: String) -> Single<CheckPhoneResponseData?> {
        guard accessService.accessToken == nil else {
            return .error(NSError.APIWrapperError.alreadyLoggedInError)
        }
        
        let deviceToken = UIDevice.current.identifierForVendor?.uuidString ?? "unknown_device"
        let request = CheckPhoneRequest(userPhone: userPhone, deviceToken: deviceToken)
        
        return provider.rx
            .request(.checkPhone(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .flatMap { response -> Single<CheckPhoneResponseData?> in
                // Only checkPhone uses HTTP 401 to signal that the call has not arrived yet.
                guard response.statusCode != 401 else { return .just(nil) }
                try response.validateLogin()
                return Single.just(response).mapAsDefaultResponse()
            }
    }
    
    func getPaymentsList(forceRefresh: Bool = false) -> Single<GetPaymentsListResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let forceRefresh = forceUpdatePayments || forceRefresh
        forceUpdatePayments = false
        
        let request = GetPaymentsListRequest(accessToken: accessToken, forceRefresh: forceRefresh)
        
        return provider.rx
            .request(.getPaymentsList(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func sendName(name: String, patronymic: String?) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = SendNameRequest(accessToken: accessToken, name: name, patronymic: patronymic)
        
        return provider.rx
            .request(.sendName(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
    
    func restore(contractNum: String?, contactId: String?, code: String?) -> Single<RestoreRequestResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        guard let contractNum = contractNum else {
            return .error(NSError.APIWrapperError.contractNumberMissingError)
        }
        
        let request = RestoreRequest(
            accessToken: accessToken,
            contract: contractNum,
            contactId: contactId,
            code: code,
            comment: nil,
            notification: nil
        )
        
        return provider.rx
            .request(.restore(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func getCurrentNotificationState() -> Single<NotificationResponseData?> {
        return notification(money: nil, enable: nil)
    }
    
    func setNotificationMoneyState(isActive: Bool) -> Single<NotificationResponseData?> {
        return notification(money: isActive, enable: nil)
    }
    
    func setNotificationEnableState(isEnabled: Bool) -> Single<NotificationResponseData?> {
        return notification(money: nil, enable: isEnabled)
    }
    
    func notification(money: Bool?, enable: Bool?) -> Single<NotificationResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = NotificationRequest(accessToken: accessToken, money: money, enable: enable)
        
        return provider.rx
            .request(.notification(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsDefaultResponse()
    }
    
    func getPhonePattern() -> Single<String?> {
        let request = PhonePrefixRequest()
        Logger.logDebug("Request data phoneprefic: \(String(describing: request))")

        return provider.rx
            .request(.phonePattern(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func deleteAccount() -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }

        let request = DeleteAccountRequest(accessToken: accessToken)

        return provider.rx
            .request(.deleteAccount(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
}
