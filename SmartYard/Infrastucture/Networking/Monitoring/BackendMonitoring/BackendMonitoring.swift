//
//  BackendMonitoring.swift
//  SmartYard
//
//  Created by Александр Попов on 19.12.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

import Foundation
import RxSwift

enum BackendStatus: Equatable { case available, unavailable, unknown }

protocol BackendMonitoring {
    var currentStatus: BackendStatus { get }
    var status: Observable<BackendStatus> { get }

    func setEnabled(_ enabled: Bool)
    func updateHealthURL(_ url: URL?)

    func reportUnavailable()                  // ретраер/слой сети сигналит: «наш API недоступен»
    func reportUnavailable(requestURL: URL?)  // то же самое, но с endpoint-ом, который упал
    func reportMaybeAvailable()               // сигнал: «похоже, оживает», триггерим /health-проверку
}
