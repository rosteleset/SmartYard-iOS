//
//  APIMotionEvent.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct APIMotionEvent: Decodable {
    
    let id: String
    let startAt: String
    let duration: Int
    
    var startDate: Date? {
        return startAt.dateFromAPIString
    }
    
}
