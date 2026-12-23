//
//  ArchiveMotionEvent.swift
//  SmartYard
//
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct ArchiveMotionEvent {
    
    let startDate: Date
    let endDate: Date
    let previewURL: URL?
    let previewType: SYImageType
    
    var title: String {
        let formatter = DateFormatter()
        
        formatter.timeZone = Calendar.serverCalendar.timeZone
        formatter.locale = Calendar.serverCalendar.locale
        formatter.dateFormat = "HH:mm:ss"
        
        return formatter.string(from: startDate)
    }
    
}
