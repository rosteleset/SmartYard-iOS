//
//  DeliveryTabsConfig.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

struct DeliveryTabs: Codable {
    let layoutVisible: Bool?
    let courierVisible: Bool?
    let officeVisible: Bool?
}

enum DeliveryTab: String, Codable, CaseIterable {
    case courier
    case office
}

struct DeliveryTabsConfig: Codable, Equatable {
    let layoutVisible: Bool
    let visibleTabs: [DeliveryTab]
}

extension DeliveryTabsConfig {
    init(deliveryTabs: DeliveryTabs) {
        var tabs: [DeliveryTab] = []
        if deliveryTabs.courierVisible != false { tabs.append(.courier) }
        if deliveryTabs.officeVisible != false { tabs.append(.office) }
        visibleTabs = tabs
        layoutVisible = tabs.count > 1 && deliveryTabs.layoutVisible != false
    }
}
