//
//  MotionPushPayload.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct MotionPushPayload {
    let houseId: String
    let cameraId: CameraID
    let eventId: String?
    let startDate: Date

    init?(userInfo: [AnyHashable: Any]) {
        guard userInfo["action"] as? String == "motion",
              let houseId = userInfo["houseId"] as? String, !houseId.isEmpty,
              let cameraId = (userInfo["cameraId"] as? String).flatMap({ CameraID($0) }),
              let startDate = (userInfo["startAt"] as? String)?.dateFromAPIString else {
            return nil
        }

        self.houseId = houseId
        self.cameraId = cameraId
        self.eventId = (userInfo["eventId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        self.startDate = startDate
    }
}
