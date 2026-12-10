//
//  BasicTransitions.swift
//  SmartYard
//
//  Created by admin on 17/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import XCoordinator

extension Transition {
    
    static func alertTransition(title: String, message: String?) -> Transition {
        let alert = UIAlertController(title: title, message: message)
        return .present(alert)
    }
    
    static func dialogTransition(title: String, message: String?, actions: [UIAlertAction], style: UIAlertController.Style = .alert) -> Transition {
        let alert = UIAlertController(title: title, message: message, preferredStyle: style)
        
        actions.forEach {
            alert.addAction($0)
        }
        
        return .present(alert)
    }
    
    static func shareTransition(items: [Any]) -> Transition {
        let activityController = UIActivityViewController(activityItems: items, applicationActivities: nil)
        
        return .present(activityController)
    }
    
    static func appSettingsTransition(title: String, message: String?) -> Transition {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        
        let cancelAction = UIAlertAction(title: L10n.Common.cancel, style: .cancel)
        
        let settingsAction = UIAlertAction(title: L10n.Common.settings, style: .default) { _ in
            UIApplication.shared.open(
                URL(string: UIApplication.openSettingsURLString)!,
                options: [:],
                completionHandler: nil
            )
        }
        
        alert.addAction(cancelAction)
        alert.addAction(settingsAction)
        
        return .present(alert)
    }
    
}
