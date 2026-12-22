//
//  HeaderView.swift
//  SmartYard
//
//  Created by Александр Попов on 16.09.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

import UIKit
import PMNibLinkableView

enum SYScreenHeaderLayout {
    static let titleTopSpacing: CGFloat = 12
}

final class HeaderView: PMNibLinkableView {

    @IBOutlet private weak var titleLabel: UILabel!
    @IBOutlet private weak var subtitleLabel: UILabel!
    @IBOutlet private weak var titleTopConstraint: NSLayoutConstraint!

    @IBInspectable var titleTopInset: CGFloat = SYScreenHeaderLayout.titleTopSpacing {
        didSet { titleTopConstraint?.constant = titleTopInset }
    }

    @IBInspectable var titleNumberOfLines: Int = 2 {
        didSet { titleLabel?.numberOfLines = titleNumberOfLines }
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        titleTopConstraint.constant = titleTopInset
        titleLabel.numberOfLines = titleNumberOfLines
    }

    func setText(_ title: String, subtitle: String = "") {
        titleLabel.text = title
        subtitleLabel.text = subtitle
        subtitleLabel.isHidden = subtitle.isEmpty
    }
    
}
