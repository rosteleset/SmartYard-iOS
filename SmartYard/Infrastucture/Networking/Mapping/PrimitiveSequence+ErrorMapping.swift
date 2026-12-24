//
//  PrimitiveSequence+ErrorMapping.swift
//  SmartYard
//
//  Created by Александр Попов on 21.12.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

import Foundation
import RxSwift
import Alamofire
import Moya

extension PrimitiveSequence where Trait == SingleTrait, Element == Response {

    func convertNoConnectionError(logPayload: Bool = true) -> PrimitiveSequence<Trait, Element> {
        let mapped = self.catch { error in
            let nsError = error as NSError

            guard nsError.domain == "Moya.MoyaError",
                  nsError.code == 6,
                  let afError = nsError.userInfo["NSUnderlyingError"] as? AFError,
                  let underlyingError = afError.underlyingError as NSError?,
                  underlyingError.domain == "NSURLErrorDomain",
                  underlyingError.code == -1009 else {
                throw error
            }

            throw NSError.APIWrapperError.noConnectionError
        }
        return logPayload ? mapped.printDebugInfo() : mapped
    }

    func trackBackend(_ backend: BackendMonitoring, _ internet: InternetMonitoring) -> Single<Response> {
        self
            .do(onSuccess: { response in
                // Учитываем только успешные ответы именно backend-хоста.
                guard 200...399 ~= response.statusCode,
                      Self.isBackendRequestURL(response.request?.url) else { return }
                backend.reportMaybeAvailable()
            }, onError: { error in
                // Если интернета реально нет — этим должен заниматься InternetMonitor,
                // backend не трогаем.
                guard internet.currentStatus == .online else { return }

                // Помечаем backend "упал" только если это сетевой фейл
                // и запрос был к backend-хосту.
                if let requestURL = Self.extractRequestURL(from: error),
                   Self.isBackendRequestURL(requestURL),
                   Self.isBackendNetworkError(error) {
                    backend.reportUnavailable(requestURL: requestURL)
                }
            })
    }

    private static func extractRequestURL(from error: Error) -> URL? {
        if let moyaError = error as? MoyaError {
            if let responseURL = moyaError.response?.request?.url {
                return responseURL
            }

            if case .underlying(let underlying, let response) = moyaError {
                if let responseURL = response?.request?.url {
                    return responseURL
                }
                return extractRequestURL(from: underlying)
            }
        }

        if let afError = error as? AFError,
           let underlying = afError.underlyingError {
            return extractRequestURL(from: underlying)
        }

        let ns = error as NSError
        if let failedURL = ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL {
            return failedURL
        }

        if let failedURLString = ns.userInfo[NSURLErrorFailingURLStringErrorKey] as? String {
            return URL(string: failedURLString)
        }

        return nil
    }

    private static func isBackendRequestURL(_ url: URL?) -> Bool {
        guard let requestURL = url,
              let backendURL = URL(string: AccessService.shared.backendURL),
              let requestHost = requestURL.host?.lowercased(),
              let backendHost = backendURL.host?.lowercased(),
              requestHost == backendHost else {
            return false
        }

        return effectivePort(for: requestURL) == effectivePort(for: backendURL)
    }

    private static func effectivePort(for url: URL) -> Int? {
        if let port = url.port { return port }

        switch url.scheme?.lowercased() {
        case "http": return 80
        case "https": return 443
        default: return nil
        }
    }

    private static func isBackendNetworkError(_ error: Error) -> Bool {
        // URLError
        if let urlError = error as? URLError {
            return isTrackedNetworkErrorCode(urlError.code.rawValue)
        }

        // AFError -> underlying URLError
        if let afError = error as? AFError,
           let underlying = afError.underlyingError as? URLError {
            return isBackendNetworkError(underlying)
        }

        // MoyaError -> underlying
        if let moyaError = error as? MoyaError {
            switch moyaError {
            case .underlying(let underlying, _):
                return isBackendNetworkError(underlying)
            default:
                return false
            }
        }

        // NSError fallback
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            return isTrackedNetworkErrorCode(ns.code)
        }

        return false
    }

    private static func isTrackedNetworkErrorCode(_ code: Int) -> Bool {
        switch code {
        case URLError.timedOut.rawValue,
                URLError.cannotFindHost.rawValue,
                URLError.cannotConnectToHost.rawValue,
                URLError.networkConnectionLost.rawValue,
                URLError.dnsLookupFailed.rawValue,
                URLError.notConnectedToInternet.rawValue,
                URLError.internationalRoamingOff.rawValue,
                URLError.dataNotAllowed.rawValue,
                URLError.secureConnectionFailed.rawValue,
                URLError.cannotLoadFromNetwork.rawValue:
            return true
        default:
            return false
        }
    }

    private func printDebugInfo() -> PrimitiveSequence<Trait, Element> {
        self.do(
            onSuccess: { response in
                var logLines: [String] = []

                if let request = response.request {
                    logLines.append("➡️ Request:")
                    logLines.append("URL: \(request.description)")

                    if let body = request.httpBody {
                        // Keep diagnostics readable even when the request contains malformed UTF-8.
                        // swiftlint:disable:next optional_data_string_conversion
                        let bodyString = String(decoding: body, as: UTF8.self)
                        logLines.append("Body: \(bodyString)")
                    }

                    logLines.append("Headers: \(String(describing: request.headers))")
                }

                logLines.append("⬅️ Response (\(response.statusCode)):")

                if let responseString = try? response.mapString(), !responseString.isEmpty {
                    logLines.append(responseString)
                } else {
                    logLines.append("<empty>")
                }

                let fullLog = logLines.joined(separator: "\n")
                Logger.logDebug(fullLog)
            },
            onError: { error in
                var logLines = ["❌ Request failed:"]

                if let requestURL = Self.extractRequestURL(from: error) {
                    logLines.append("URL: \(requestURL.absoluteString)")
                } else {
                    logLines.append("URL: <unknown>")
                }

                let nsError = error as NSError
                logLines.append("Error: \(nsError.domain)(\(nsError.code)) \(nsError.localizedDescription)")

                if let moyaError = error as? MoyaError,
                   let response = moyaError.response {
                    logLines.append("⬅️ Response (\(response.statusCode)):")

                    if let responseString = try? response.mapString(), !responseString.isEmpty {
                        logLines.append(responseString)
                    } else {
                        logLines.append("<empty>")
                    }
                }

                Logger.logDebug(logLines.joined(separator: "\n"))
            }
        )
    }
}
