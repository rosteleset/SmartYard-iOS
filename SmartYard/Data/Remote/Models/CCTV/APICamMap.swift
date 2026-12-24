//
//  APICamMap.swift
//  SmartYard
//
//  Created by Александр Васильев on 27.04.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation

struct APICamMap: Decodable {
    /// Id домофона
    let id: Int
    
    /// базовый url потока
    let url: String
    
    /// token
    let token: String
    
    let serverType: DVRServerType
    
    let hlsMode: DVRHLSMode
    
    let entranceId: Int?
    
    let hasSound: Bool
    
    private enum CodingKeys: String, CodingKey {
        case id
        case url
        case token
        case serverType
        case hlsMode
        case entranceId
        case hasSound
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = Int(try container.decode(String.self, forKey: .id)) ?? 0
        url = try container.decode(String.self, forKey: .url)
        token = try container.decode(String.self, forKey: .token)
        serverType = (try? container.decode(DVRServerType.self, forKey: .serverType)) ?? .flussonic
        hlsMode = (try? container.decode(DVRHLSMode.self, forKey: .hlsMode)) ?? .fmp4
        entranceId = try? container.decode(
            DoorEntrance.self,
            forKey: .entranceId
        ).id
        hasSound = (try? container.decode(Bool.self, forKey: .hasSound)) ?? false
    }
    
}
