//
//  APICCTV.swift
//  SmartYard
//
//  Created by admin on 25/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import CoreLocation
import SwifterSwift

enum DVRServerType: String, Decodable, EmptyDataInitializable {
    case flussonic
    case nimble
    case macroscop
    case trassir
    case forpost

    init () {
        self = .flussonic
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        // Sesame DVR uses the Flussonic stream, preview and archive paths.
        if value == "sesame" {
            self = .flussonic
        } else if let server = Self(rawValue: value) {
            self = server
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown DVR type"
            )
        }
    }
}

enum DVRHLSMode: String, Decodable, EmptyDataInitializable {
    case mpegts
    case fmp4
    init () {
        self = .fmp4
    }
}

struct APICCTV: Decodable {
    
    let houseId: Int?
    let id: Int
    let name: String
    let lat: String
    let lon: String
    let coordinate: CLLocationCoordinate2D
    let sourceCoordinate: CLLocationCoordinate2D?
    let parking: ParkingSummary?
    let video: String
    let token: String
    let serverType: DVRServerType?
    let hlsMode: DVRHLSMode
    let hasSound: Bool
    
    private enum CodingKeys: String, CodingKey {
        case houseId
        case id
        case name
        case lat
        case lon
        case url
        case token
        case serverType
        case hlsMode
        case hasSound
        case parking
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        houseId = try? container.decode(Int.self, forKey: .houseId)
        
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        
        let latRaw = (try? container.decode(String.self, forKey: .lat))
            ?? (try? container.decode(Double.self, forKey: .lat)).map { String($0) }
        let lonRaw = (try? container.decode(String.self, forKey: .lon))
            ?? (try? container.decode(Double.self, forKey: .lon)).map { String($0) }

        if let latRaw, let lonRaw, let latitude = Double(latRaw), let longitude = Double(lonRaw),
           CLLocationCoordinate2DIsValid(.init(latitude: latitude, longitude: longitude)) {
            lat = latRaw
            lon = lonRaw
            coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            sourceCoordinate = coordinate
        } else {
            lat = Constants.defaultMapCenterCoordinates.latitude.string
            lon = Constants.defaultMapCenterCoordinates.longitude.string
            coordinate = Constants.defaultMapCenterCoordinates
            sourceCoordinate = nil
        }

        parking = try? container.decode(ParkingSummary.self, forKey: .parking)
        video = try container.decode(String.self, forKey: .url)
        token = try container.decode(String.self, forKey: .token)
        serverType = try? container.decode(DVRServerType.self, forKey: .serverType)
        hlsMode = (try? container.decode(DVRHLSMode.self, forKey: .hlsMode)) ?? .fmp4
        hasSound = (try? container.decode(Bool.self, forKey: .hasSound)) ?? false
    }
}
