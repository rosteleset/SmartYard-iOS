//
//  MotionEventsRequest.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct MotionEventsRequest {
    
    let accessToken: String
    let cameraId: Int
    let from: String
    let to: String
    
}

extension MotionEventsRequest {
    
    var requestParameters: [String: Any] {
        return [
            "cameraId": cameraId,
            "from": from,
            "to": to
        ]
    }
    
}
