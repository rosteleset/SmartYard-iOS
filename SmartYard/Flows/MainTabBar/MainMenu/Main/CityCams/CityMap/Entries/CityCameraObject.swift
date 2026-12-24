//
//  CityCameraObject.swift
//  SmartYard
//
//  Created by Александр Васильев on 14.02.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation
import CoreLocation
import Observation

@Observable
final class CityCameraObject {
    let stream: CameraObject
    let destination: CLLocationCoordinate2D?
    var parking: ParkingSummary?

    var name: String { stream.name }
    var id: Int { stream.id }
    var position: CLLocationCoordinate2D { stream.position }
    var cameraNumber: Int { stream.cameraNumber }

    init(
        camera: APICCTV,
        number: Int,
        api: APIWrapper
    ) {
        stream = CameraObject(
            id: camera.id,
            position: camera.coordinate,
            cameraNumber: number,
            name: camera.name,
            video: camera.video,
            token: camera.token,
            serverType: camera.serverType,
            hlsMode: camera.hlsMode,
            hasSound: camera.hasSound
        ).renewable(
            using: api,
            source: .overview
        )
        parking = camera.parking
        destination = camera.sourceCoordinate.flatMap { $0.isParkingDestination ? $0 : nil }
    }

    var title: (name: String, address: String) {
        for separator: Character in ["/", "|"] {
            let components = name.split(separator: separator, maxSplits: 1)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            if components.count == 2 { return (components[0], components[1]) }
        }
        return (name, "")
    }
}
