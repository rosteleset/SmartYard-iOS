//
//  ParanoidPushPayload.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct ParanoidPushPayload: Equatable {
    let title: String
    let body: String
    let date: String
    let houseId: String?
    let hash: String?
    let imageUrl: String?

    init?(
        userInfo: [AnyHashable: Any],
        notificationTitle: String?,
        notificationBody: String?,
        providerBaseURL: String,
        serverTimeZone: String,
        now: Date = Date(),
        addressForHouse: (String) -> String? = { _ in nil }
    ) {
        guard Self.isParanoidAction(userInfo) else { return nil }

        title = Self.stringValue(for: "title", in: userInfo)
            ?? Self.stringValue(for: "gcm.notification.title", in: userInfo)
            ?? Self.alertValue(for: "title", in: userInfo)
            ?? notificationTitle
            ?? ""

        let message = Self.stringValue(for: "body", in: userInfo)
            ?? Self.stringValue(for: "gcm.notification.body", in: userInfo)
            ?? Self.alertValue(for: "body", in: userInfo)
            ?? Self.stringValue(for: "msg", in: userInfo)
            ?? notificationBody
            ?? ""
        houseId = Self.houseIdentifier(in: userInfo)
        if let address = houseId.flatMap(addressForHouse), !address.isEmpty, !message.contains(address) {
            body = address + "\n" + message
        } else {
            body = message
        }

        hash = Self.snapshotHash(in: userInfo)
        imageUrl = hash.map { Self.imageURL(providerBaseURL: providerBaseURL, hash: $0) }
        date = Self.formattedDate(
            timestamp: userInfo["timestamp"],
            serverTimeZone: serverTimeZone,
            now: now
        )
    }

    static func isParanoidAction(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard userInfo["extension"] == nil, let action = MessageType.action(in: userInfo) else { return false }
        if action == "paranoid" { return true }
        // An operator may rename the observation action. Never override calls or known message routes.
        return !action.isEmpty && MessageType(rawValue: action) == nil
            && houseIdentifier(in: userInfo) != nil
            && unixSeconds(from: userInfo["timestamp"]) != nil
            && snapshotHash(in: userInfo) != nil
    }

    private static func houseIdentifier(in userInfo: [AnyHashable: Any]) -> String? {
        let value = userInfo["houseId"]
        let id = (value as? String).flatMap(Int.init) ?? (value as? Int)
        guard let id, id > 0 else { return nil }
        return String(id)
    }

    static func snapshotHash(in userInfo: [AnyHashable: Any]) -> String? {
        guard let hash = userInfo["hash"] as? String, !hash.isEmpty,
              hash != ".", hash != "..",
              hash.rangeOfCharacter(from: CharacterSet(charactersIn: "/?#%\\")) == nil else { return nil }
        return hash
    }

    static func keyValuePayload(
        userInfo: [AnyHashable: Any],
        providerBaseURL: String,
        serverTimeZone: String,
        now: Date = Date()
    ) -> ParanoidPushPayload? {
        return ParanoidPushPayload(
            userInfo: userInfo,
            notificationTitle: nil,
            notificationBody: nil,
            providerBaseURL: providerBaseURL,
            serverTimeZone: serverTimeZone,
            now: now
        )
    }

    static func imageURL(providerBaseURL: String, hash: String) -> String {
        let separator = providerBaseURL.hasSuffix("/") ? "" : "/"
        return providerBaseURL + separator + "call/camshot/" + hash
    }

    static func formattedDate(
        timestamp: Any?,
        serverTimeZone: String,
        now: Date = Date()
    ) -> String {
        let date: Date = {
            guard let seconds = unixSeconds(from: timestamp) else { return now }
            return Date(timeIntervalSince1970: TimeInterval(seconds))
        }()

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU_POSIX")
        formatter.timeZone = TimeZone(identifier: serverTimeZone) ?? TimeZone.current
        formatter.dateFormat = "dd.MM.yyyy, HH:mm:ss"
        return formatter.string(from: date)
    }

    private static func unixSeconds(from timestamp: Any?) -> Int64? {
        switch timestamp {
        case let value as Int:
            return Int64(value)
        case let value as Int64:
            return value
        case let value as Double:
            return Int64(value)
        case let value as String:
            return Int64(value)
        default:
            return nil
        }
    }

    private static func stringValue(for key: String, in userInfo: [AnyHashable: Any]) -> String? {
        return userInfo[key] as? String
    }

    private static func alertValue(for key: String, in userInfo: [AnyHashable: Any]) -> String? {
        guard let aps = userInfo["aps"] as? [AnyHashable: Any] else { return nil }

        if let alert = aps["alert"] as? [AnyHashable: Any] {
            return alert[key] as? String
        }

        if key == "body",
           let alert = aps["alert"] as? String {
            return alert
        }

        return nil
    }
}
