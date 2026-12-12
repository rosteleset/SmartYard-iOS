//
//  SettingsControlPanelCell.swift
//  SmartYard
//
//  Created by admin on 10/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import RxSwift
import RxCocoa
import SnapKit

final class SettingsControlPanelCell: CustomBorderCollectionViewCell, HasDisposeBag {

    @IBOutlet private weak var serviceStack: UIStackView!

    private let buttonSize: CGFloat = 40
    private let preferredSpacing: CGFloat = 12
    private let minimumSpacing: CGFloat = 6
    private let serviceButtons = SettingsServiceType.panelOrder.map {
        (service: $0, button: UIButton(type: .custom))
    }

    override func awakeFromNib() {
        super.awakeFromNib()

        contentView.insetsLayoutMarginsFromSafeArea = false
        let margins = contentView.layoutMarginsGuide
        serviceStack.snp.makeConstraints { make in
            make.leading.greaterThanOrEqualTo(margins.snp.leading)
            make.trailing.lessThanOrEqualTo(margins.snp.trailing)
        }

        serviceStack.add(serviceButtons.map { $0.button })
        serviceButtons.forEach { service, button in
            button.setImage(service.unselectedIcon, for: .normal)
            button.setImage(service.selectedIcon, for: .selected)
            button.accessibilityLabel = service.localizedTitle
            button.contentHorizontalAlignment = .fill
            button.contentVerticalAlignment = .fill
            button.imageView?.contentMode = .scaleAspectFit
            button.snp.makeConstraints { make in
                make.width.equalTo(buttonSize).priority(999)
                make.height.equalTo(buttonSize)
            }
        }
    }

    override func layoutSubviews() {
        let visibleCount = CGFloat(serviceButtons.count { !$0.button.isHidden })
        let margins = contentView.directionalLayoutMargins
        let availableWidth = contentView.bounds.width - margins.leading - margins.trailing
        let availableSpacing = (availableWidth - visibleCount * buttonSize) / max(visibleCount - 1, 1)
        let spacing = min(preferredSpacing, max(minimumSpacing, availableSpacing))
        if serviceStack.spacing != spacing {
            serviceStack.spacing = spacing
        }

        super.layoutSubviews()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        resetDisposeBag()
    }

    func bind(with outerSubject: PublishSubject<SettingsServiceType>) {
        let taps = serviceButtons.map { service, button in
            button.rx.tap.map { service }
        }
        Observable.merge(taps)
            .bind(to: outerSubject)
            .disposed(by: disposeBag)
    }

    func configure(with serviceStates: [SettingsServiceType: Bool], horizontalInset: CGFloat) {
        contentView.directionalLayoutMargins = .init(
            top: 0,
            leading: horizontalInset,
            bottom: 0,
            trailing: horizontalInset
        )
        serviceButtons.forEach { service, button in
            let state = serviceStates[service]
            button.isSelected = state == true
            button.isEnabled = state != nil
            button.isHidden = state == nil
        }
        setNeedsLayout()
    }
}
