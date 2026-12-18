//
//  RemoveLicensePlateRequest.swift
//  SmartYard
//
//  Created by Александр Попов on 09.06.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

struct RemoveLicensePlateRequest {
    
    let accessToken: String
    let flatId: Int
    let number: String
    let countryCode: String?
    
}

extension RemoveLicensePlateRequest {
    
    var requestParameters: [String: Any] {
        var parameters: [String: Any] = ["flatId": flatId, "number": number]
        parameters["countryCode"] = countryCode
        return parameters
    }
    
}
