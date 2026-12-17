//
//  APIWrapper+Address.swift
//  SmartYard
//
//  Created by admin on 23/03/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import RxSwift
import RxCocoa
import Moya
import RxMoya

extension APIWrapper {
    
    func registerQR(qr: String) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        do {
            let request = try RegisterQRRequest(accessToken: accessToken, qr: qr, backendURL: accessService.backendURL)
            return registerQR(request: request).flatMap { message in
                if let message {
                    return .error(NSError.APIWrapperError.qrRegistrationFailed(reason: message))
                }
                return .just(())
            }
        } catch {
            return .error(error)
        }
    }

    func registerAddressLink(_ request: RegisterQRRequest) -> Observable<String?> {
        let attempt = internet.status
            .filter { $0 == .online }
            .take(1)
            .observe(on: MainScheduler.instance)
            .flatMap { [weak self] _ -> Observable<String?> in
                guard let self,
                      accessService.accessToken == request.accessToken,
                      accessService.backendURL == request.backendURL.absoluteString else { return .empty() }
                return registerQR(request: request).asObservable()
            }

        return attempt.catch { error in
            guard error as NSError == NSError.APIWrapperError.noConnectionError else { throw error }
            return attempt
        }
    }

    // RBT sends a message for both accepted and rejected requests. Other servers return 204.
    private func registerQR(request: RegisterQRRequest) -> Single<String?> {
        provider.rx
            .request(.registerQR(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .map { response in
                switch response.statusCode {
                case 204:
                    return nil
                case 200:
                    guard let result = try? response.map(BaseAPIResponse<String>.self) else {
                        throw NSError.APIWrapperError.baseResponseMappingError
                    }
                    guard let message = result.data else { throw NSError.APIWrapperError.noDataError }
                    return message
                default:
                    throw response.extractBaseAPIResponseError()
                }
            }
    }

    func getCurrentIntercomState(flatId: String) -> Single<IntercomResponseData?> {
        return intercom(flatId: flatId, forceRefresh: true, settings: nil)
    }
    
    func grantHourGuestAccess(enable: Bool, flatId: String) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(
            autoOpen: enable ? Date().dateHourAfter : Date().adding(.day, value: -10)
        )
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomCMSState(flatId: String, isEnabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(cms: isEnabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomVoIPState(flatId: String, isEnabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(voip: isEnabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomWhiteRabbitState(flatId: String, isEnabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(whiteRabbit: isEnabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomPaperBillState(flatId: String, isEnabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(paperBill: isEnabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomDisablePlogState(flatId: String, isDisabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(disablePlog: isDisabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomHiddenPlogState(flatId: String, isHidden: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(hiddenPlog: isHidden)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomFRSDisabledState(flatId: String, isDisabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(frsDisabled: isDisabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func setIntercomLPRSDisabledState(flatId: String, isDisabled: Bool) -> Single<IntercomResponseData?> {
        let settings = APIIntercomSettings.create(lprsDisabled: isDisabled)
        return intercom(flatId: flatId, forceRefresh: true, settings: settings)
    }
    
    func intercom(flatId: String, forceRefresh: Bool = true, settings: APIIntercomSettings?) -> Single<IntercomResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = IntercomRequest(
            accessToken: accessToken,
            forceRefresh: forceRefresh,
            flatId: flatId,
            settings: settings
        )
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.intercom(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsDefaultResponse()
    }
    
    func plogDays(flatId: Int, events: EventsFilter? = .all, forceRefresh: Bool = false) -> Single<PlogDaysResponseData?> {
        return plogDays(flatId: String(flatId), events: events, forceRefresh: forceRefresh)
    }
    
    func plogDays(flatId: String, events: EventsFilter? = .all, forceRefresh: Bool = false) -> Single<PlogDaysResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = PlogDaysRequest(
            accessToken: accessToken,
            forceRefresh: forceRefresh,
            flatId: flatId,
            events: events
        )
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.plogDays(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func plog(flatId: Int, fromDate: Date, forceRefresh: Bool = false) -> Single<PlogResponseData?> {
        return plog(flatId: String(flatId), fromDate: fromDate, forceRefresh: forceRefresh)
    }
    
    func plog(flatId: String, fromDate: Date, forceRefresh: Bool = false) -> Single<PlogResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = PlogRequest(
            accessToken: accessToken,
            forceRefresh: forceRefresh,
            flatId: flatId,
            fromDate: fromDate
        )
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.plog(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }

    func trackEvent(
        flatId: Int,
        eventType: Int,
        eventDetail: String,
        comments: String
    ) -> Single<TrackEventResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }

        let request = TrackEventRequest(
            accessToken: accessToken,
            flatId: flatId,
            eventType: eventType,
            eventDetail: eventDetail,
            comments: comments
        )
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.trackEvent(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsDefaultResponse()
            .mapToOptional()
    }

    func untrackEvent(watcherId: Int) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }

        let request = UntrackEventRequest(accessToken: accessToken, watcherId: watcherId)
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.untrackEvent(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }

    func getTrackedEvents(flatId: Int) -> Single<[APITrackedEvent]?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }

        let request = GetTrackedEventsRequest(accessToken: accessToken, flatId: flatId)
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.getTrackedEvents(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func openDoor(domophoneId: String, doorId: Int?, blockReason: String?) -> Single<Void?> {
        let decision = DoorOpeningDecision.resolve(
            accessToken: accessService.accessToken,
            domophoneId: domophoneId,
            doorId: doorId,
            blockReason: blockReason
        )

        let requestData: DoorOpeningRequestData
        switch decision {
        case .reject(.missingAccessToken):
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        case let .reject(.blocked(reason)):
            return .error(NSError.APIWrapperError.doorBlockedError(reason: reason))
        case let .send(data):
            requestData = data
        }

        let request = OpenDoorRequest(
            accessToken: requestData.accessToken,
            domophoneId: requestData.domophoneId,
            doorId: requestData.doorId
        )
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.openDoor(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
    
    func resetCode(flatId: String) -> Single<ResetCodeResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = ResetCodeRequest(
            accessToken: accessToken,
            flatId: flatId
        )
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.resetCode(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsDefaultResponse()
    }
    
    func getSettingsAddresses(forceRefresh: Bool = false) -> Single<GetSettingsListResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let forceRefresh = forceUpdateSettings || forceRefresh
        forceUpdateSettings = false
        
        let request = GetSettingsListRequest(
            accessToken: accessToken,
            forceRefresh: forceRefresh
        )
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.getSettingsList(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func getCamMap() -> Single<CamMapCCTVResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = CamMapCCTVRequest(accessToken: accessToken)
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.getCamMap(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func getAddressList(forceRefresh: Bool = false) -> Single<GetAddressListResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let forceRefresh = forceUpdateAddress || forceRefresh
        forceUpdateAddress = false
        
        let request = GetAddressListRequest(
            accessToken: accessToken,
            forceRefresh: forceRefresh
        )
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.getAddressList(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }

    func getStories(forceRefresh: Bool = false) -> Single<GetStoriesResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }

        let request = GetStoriesRequest(
            accessToken: accessToken,
            forceRefresh: forceRefresh
        )
        Logger.logDebug("Request data: \(String(describing: request))")

        return provider.rx
            .request(.getStories(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
    func grantAccess(
        flatId: String,
        guestPhone: String,
        type: APIRoommateAccessType,
        numberOfHours: Int = 24
    ) -> Single<Void?> {
        let expire: Date? = {
            guard type == .outer else {
                return nil
            }
            
            return Calendar.current.date(byAdding: .hour, value: numberOfHours, to: Date())
        }()
        
        return access(flatId: flatId, guestPhone: guestPhone, type: type, expire: expire)
    }
    
    func revokeAccess(
        flatId: String,
        clientId: String?,
        guestPhone: String,
        type: APIRoommateAccessType
    ) -> Single<Void?> {
        return access(
            flatId: flatId,
            clientId: clientId,
            guestPhone: guestPhone,
            type: type,
            expire: Date.distantPast
        )
    }
    
    func deleteAddress(flatId: String, clientId: String?) -> Single<Void?> {
        guard let phone = accessService.clientPhoneNumber else {
            return .error(NSError.APIWrapperError.userPhoneMissing)
        }
        
        return access(
            flatId: flatId,
            clientId: clientId,
            guestPhone: AccessService.shared.phonePrefix + phone,
            expire: Date.distantPast
        )
    }
    
    func access(
        flatId: String,
        clientId: String? = nil,
        guestPhone: String? = nil,
        type: APIRoommateAccessType? = nil,
        expire: Date? = nil
    ) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = AccessRequest(
            accessToken: accessToken,
            flatId: flatId,
            clientId: clientId,
            guestPhone: guestPhone,
            type: type,
            expire: expire
        )
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.access(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
    
    func resendSMS(flatId: String, guestPhone: String) -> Single<Void?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = ResendRequest(
            accessToken: accessToken,
            flatId: flatId,
            guestPhone: guestPhone
        )
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.resend(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsVoidResponse()
            .mapToOptional()
    }
    
    func getOffices() -> Single<OfficesResponseData?> {
        guard let accessToken = accessService.accessToken else {
            return .error(NSError.APIWrapperError.accessTokenMissingError)
        }
        
        let request = OfficesRequest(accessToken: accessToken)
        Logger.logDebug("Request data: \(String(describing: request))")
        
        return provider.rx
            .request(.offices(request: request))
            .convertNoConnectionError()
            .trackBackend(backend, internet)
            .mapAsEmptyDataInitializableResponse()
            .mapToOptional()
    }
    
}
