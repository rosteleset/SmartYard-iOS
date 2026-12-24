//
//  MessageType.swift
//  SmartYard
//
//  Created by admin on 24/03/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

enum MessageType: String {
    
    case inbox
    case money
    case chat
    case newAddress
    case paySuccess
    case payError
    case videoReady

    static func action(in userInfo: [AnyHashable: Any]) -> String? {
        userInfo["action"] as? String ?? userInfo["pushAction"] as? String
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let action = Self.action(in: userInfo) else { return nil }
        self.init(rawValue: action)
    }

    var isInboxMessage: Bool { self == .inbox || self == .money }
    
}
