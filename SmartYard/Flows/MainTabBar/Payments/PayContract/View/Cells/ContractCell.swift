//
//  ContractCell.swift
//  SmartYard
//
//  Created by Mad Brains on 03.04.2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import RxSwift
import RxCocoa
import SnapKit

final class ContractCell: UICollectionViewCell, HasDisposeBag {

    @IBOutlet private weak var contractNumLabel: UILabel!
    @IBOutlet private weak var balanceLabel: UILabel!
    @IBOutlet private weak var recommendedSumHintLabel: UILabel!
    @IBOutlet private weak var recommendedSumLabel: UILabel!
    @IBOutlet private weak var payButton: BlueButton!
    @IBOutlet private weak var openFullPersonalAccountButton: UIButton!
    
    @IBOutlet private weak var serviceStack: UIStackView!

    private let serviceIndicators = SettingsServiceType.panelOrder.map { service in
        let indicator = UIImageView(image: service.paymentIcon)
        indicator.contentMode = .scaleAspectFit
        indicator.isAccessibilityElement = true
        indicator.accessibilityLabel = service.localizedTitle
        return (service: service, indicator: indicator)
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        
        contractNumLabel.text = nil
        balanceLabel.text = nil
        recommendedSumLabel.text = nil

        serviceStack.add(serviceIndicators.map { $0.indicator })
        serviceIndicators.forEach { entry in
            entry.indicator.snp.makeConstraints { make in
                make.width.equalTo(32).priority(999)
                make.height.equalTo(32)
            }
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        resetDisposeBag()
    }
    
    func configure(with item: APIPaymentsListAccount) {
        contractNumLabel.text = item.contractName
        
        let formattedBalance = item.balance == 0 ? "0" : String(item.balance)
        balanceLabel.text = formattedBalance.replacingOccurrences(of: ".", with: ",") + " ₽"
        
        recommendedSumLabel.text = String(item.payAdvice ?? 0).replacingOccurrences(of: ".", with: ",") + " ₽"
        recommendedSumLabel.isHidden = item.payAdvice == nil
        recommendedSumHintLabel.isHidden = item.payAdvice == nil
        
        let serviceStates = item.servicesAvailability
        serviceIndicators.forEach { service, indicator in
            let isConnected = serviceStates[service] == true
            indicator.tintColor = isConnected ? .SmartYard.blue : .SmartYard.gray
            indicator.accessibilityTraits = isConnected ? [.image, .selected] : .image
        }

        openFullPersonalAccountButton.isHidden = item.lcab == nil
    }
    
    func bind(with payOuterSubject: PublishSubject<Void>, openLkOuterSubject: PublishSubject<Void>) {
        payButton.rx.tap
            .bind(to: payOuterSubject)
            .disposed(by: disposeBag)
        
        openFullPersonalAccountButton.rx.tap
            .bind(to: openLkOuterSubject)
            .disposed(by: disposeBag)
    }
    
}

private extension SettingsServiceType {
    var paymentIcon: UIImage? {
        let assetName: String
        switch self {
        case .internet: assetName = "PayWiFiIcon"
        case .iptv: assetName = "PayMonitorIcon"
        case .ctv: assetName = "PayCableTVIcon"
        case .phone: assetName = "PayCallIcon"
        case .gsm: assetName = "PayMobilePhoneIcon"
        case .domophone: assetName = "PayKeyIcon"
        case .cctv: assetName = "PayEyeIcon"
        }
        return UIImage(named: assetName)?.withRenderingMode(.alwaysTemplate)
    }
}
