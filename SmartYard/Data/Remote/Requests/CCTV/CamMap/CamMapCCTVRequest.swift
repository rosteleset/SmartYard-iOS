//
//  CamMapCCTVRequest.swift
//  SmartYard
//
//  Created by Александр Васильев on 27.04.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation

struct CamMapCCTVRequest {
    
    let accessToken: String
    let forceRefresh: Bool
}

extension CamMapCCTVRequest {
    var requestParameters: [String: Any] {
        return [:]
    }
}
