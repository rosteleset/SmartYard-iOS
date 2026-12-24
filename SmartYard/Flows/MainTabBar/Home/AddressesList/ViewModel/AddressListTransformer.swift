//
//  AddressListTransformer.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct DoorEntrance: Decodable {
    let id: Int?
    let label: String?

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let number = try? value.decode(Int.self) {
            id = number
            label = nil
        } else {
            let text = try value.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines)
            id = Int(text)
            label = id == nil && !text.isEmpty ? text : nil
        }
    }

    var identity: String? { id.map(String.init) ?? label }
}

enum AddressListTransformer {
    static func cameraIndices(
        doors: [(panel: Int?, entrance: Int?, output: Int)],
        cameras: [(panel: Int, entrance: Int?)]
    ) -> [Int?] {
        var result = [Int?](repeating: nil, count: doors.count)
        var used = Set<Int>()

        // Reserve exact matches before assigning any legacy camera without an entrance ID.
        for (index, door) in doors.enumerated() {
            guard let panel = door.panel, let entrance = door.entrance,
                  let match = cameras.indices.first(where: {
                      !used.contains($0) && cameras[$0].panel == panel && cameras[$0].entrance == entrance
                  }) else { continue }
            result[index] = match
            used.insert(match)
        }

        for (index, door) in doors.enumerated() where result[index] == nil {
            guard let panel = door.panel else { continue }
            let candidates = cameras.indices.filter { cameras[$0].panel == panel }
            func isCompatible(_ candidate: Int) -> Bool {
                !used.contains(candidate) && (door.entrance == nil || cameras[candidate].entrance == nil)
            }

            let preferred = candidates.indices.contains(door.output) ? candidates[door.output] : nil
            let match = preferred.flatMap { isCompatible($0) ? $0 : nil } ?? candidates.first(where: isCompatible)
            if let match {
                result[index] = match
                used.insert(match)
            }
        }
        return result
    }

    static func removingDuplicates<Element, Identifier: Hashable>(
        from elements: [Element],
        identifiedBy identifier: (Element) -> Identifier
    ) -> [Element] {
        var seenIdentifiers = Set<Identifier>()

        return elements.filter { element in
            seenIdentifiers.insert(identifier(element)).inserted
        }
    }

    static func sorted<Element, Identifier: Equatable>(
        _ elements: [Element],
        savedOrder: [Identifier],
        identifier: (Element) -> Identifier,
        title: (Element) -> String,
        hasDoors: (Element) -> Bool
    ) -> [Element] {
        guard !savedOrder.isEmpty else {
            let alphabetical = elements.sorted {
                title($0).localizedCaseInsensitiveCompare(title($1)) == .orderedAscending
            }
            let withDoors = alphabetical.filter(hasDoors)
            let withoutDoors = alphabetical.filter { !hasDoors($0) }

            return withDoors + withoutDoors
        }

        return elements.sorted { lhs, rhs in
            let lhsIndex = savedOrder.firstIndex(of: identifier(lhs)) ?? Int.max
            let rhsIndex = savedOrder.firstIndex(of: identifier(rhs)) ?? Int.max

            return lhsIndex != rhsIndex
                ? lhsIndex < rhsIndex
                : title(lhs).localizedCaseInsensitiveCompare(title(rhs)) == .orderedAscending
        }
    }
}
