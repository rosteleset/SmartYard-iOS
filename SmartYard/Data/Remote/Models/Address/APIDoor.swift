//
//  APIDoor.swift
//  SmartYard
//
//  Created by admin on 25/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation

struct APIDoor: Decodable {
    
    let domophoneId: String
    let doorId: Int
    let entrance: DoorEntrance?
    let type: DomophoneObjectType
    let name: String
    let blocked: String?
    let dst: String?
    let doorCode: String?

    private enum CodingKeys: String, CodingKey {
        case domophoneId
        case doorId
        case entrance
        case type = "icon"
        case name
        case blocked
        case dst
        case doorCode
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        domophoneId = try container.decode(String.self, forKey: .domophoneId)
        doorId = try container.decode(Int.self, forKey: .doorId)
        entrance = try? container.decode(
            DoorEntrance.self,
            forKey: .entrance
        )
        
        let iconRawValue = try container.decode(String.self, forKey: .type)
        type = try DomophoneObjectType(rawValue: iconRawValue).unwrapped(or: NSError.APIWrapperError.noDataError)
        
        blocked = try? container.decode(String.self, forKey: .blocked)
        name = try container.decode(String.self, forKey: .name)
        dst = try? container.decode(String.self, forKey: .dst)
        doorCode = try? container.decode(String.self, forKey: .doorCode)
    }
    
}
