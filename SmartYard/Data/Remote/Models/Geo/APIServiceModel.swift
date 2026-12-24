//
//  APIServiceModel.swift
//  SmartYard
//
//  Created by Mad Brains on 26.02.2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation

struct APIServiceModel: Decodable {
    
    let icon: String
    let title: String
    let description: String
    let isAvailableByDefault: Bool
    let canChange: Bool
    
    private enum CodingKeys: String, CodingKey {
        case icon
        case title
        case description
        case isAvailableByDefault = "byDefault"
        case canChange
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        icon = try container.decode(String.self, forKey: .icon)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decodeIfPresent(
            String.self,
            forKey: .description
        ) ?? ""
        isAvailableByDefault = try container.decodeIfPresent(
            String.self,
            forKey: .isAvailableByDefault
        ) == "t"
        let changeFlag = try container.decodeIfPresent(
            String.self,
            forKey: .canChange
        )
        canChange = changeFlag == nil || changeFlag == "t"
    }
    
}
