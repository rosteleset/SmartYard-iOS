// Created by Александр Попов. Copyright © 2026 Sesameware.

import CoreLocation
import Foundation

struct ParkingSummary: Decodable, Equatable {
    let capacity: Int
    let free: Int
    let processedAt: Date

    var markerLabel: String { free > 99 ? "99+" : String(free) }

    private enum CodingKeys: CodingKey {
        case capacity, free, processedAt
    }

    private static let timestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        capacity = try values.decode(Int.self, forKey: .capacity)
        free = try values.decode(Int.self, forKey: .free)
        let timestamp = try values.decode(String.self, forKey: .processedAt)
        guard capacity >= 0, (0...capacity).contains(free),
              let date = Self.timestamp.date(from: timestamp) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid parking summary"))
        }
        processedAt = date
    }
}

struct ParkingDetail: Decodable, Equatable {
    struct Point: Decodable, Equatable {
        let x: CGFloat // swiftlint:disable:this identifier_name
        let y: CGFloat // swiftlint:disable:this identifier_name
    }

    struct Area: Decodable, Equatable {
        let name: String
        let capacity: Int
        let points: [Point]
        let freeSpaces: [[Point]]
    }

    let summary: ParkingSummary
    let frameSize: CGSize
    let frameID: String
    let areas: [Area]

    private enum CodingKeys: CodingKey {
        case frameWidth, frameHeight, frameUrl, areas
    }

    init(from decoder: Decoder) throws {
        summary = try ParkingSummary(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let width = try values.decode(Int.self, forKey: .frameWidth)
        let height = try values.decode(Int.self, forKey: .frameHeight)
        let url = try values.decode(URL.self, forKey: .frameUrl)
        // Use only the frame identifier. Authorization always stays on the operator's API.
        let identifier = url.lastPathComponent
        guard width > 0, height > 0, url.path.hasSuffix("/cctv/parkingFrame/" + identifier),
              (1...64).contains(identifier.count),
              identifier.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid parking frame"))
        }
        frameSize = CGSize(width: width, height: height)
        frameID = identifier
        areas = try values.decode([Area].self, forKey: .areas)
    }
}

extension CLLocationCoordinate2D {
    var isParkingDestination: Bool {
        CLLocationCoordinate2DIsValid(self) && (latitude != 0 || longitude != 0)
    }
}
