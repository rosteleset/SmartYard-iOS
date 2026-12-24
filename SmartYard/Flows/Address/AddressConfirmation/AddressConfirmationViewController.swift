//
//  AddressConfirmationViewController.swift
//  SmartYard
//
//  Created by Mad Brains on 11.02.2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import RxCocoa
import RxSwift
import JGProgressHUD
import SwifterSwift

final class AddressConfirmationViewController: BaseViewController, LoaderPresentable {

    @IBOutlet private weak var headerView: HeaderView!
    @IBOutlet private weak var segmentControlContainerView: UIView!
    @IBOutlet private weak var officeView: ServiceFromOfficeView!
    @IBOutlet private weak var courierView: ServiceFromCourierView!
    @IBOutlet private weak var fakeNavBar: FakeNavBar!

    var loader: JGProgressHUD?

    private let viewModel: AddressConfirmationViewModel

    init(viewModel: AddressConfirmationViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureUI()
        bind()
    }

    private func configureUI() {
        headerView.setText(
            L10n.Address.Confirmation.title,
            subtitle: L10n.Address.Confirmation.subtitle
        )
    }

    private func updateUI(with config: DeliveryTabsConfig) {
        segmentControlContainerView.isHidden = !config.layoutVisible
        guard !config.visibleTabs.isEmpty else {
            courierView.isHidden = true
            officeView.isHidden = true
            headerView.setText(
                L10n.Address.Confirmation.title,
                subtitle: L10n.Address.Confirmation.unavailable
            )
            return
        }

        let segmentControlView: (UIView & SmartYardSegmentControlViewProtocol)
        if #available (iOS 26.0, *) {
            segmentControlView = SmartYardSegmentControlView()
        } else {
            segmentControlView = SmartYardUnderlineSegmentedControlView()
        }

        let tabs = config.visibleTabs
        segmentControlView.titles = tabs.map(\.title)

        segmentControlView.translatesAutoresizingMaskIntoConstraints = false
        segmentControlContainerView.addSubview(segmentControlView)
        segmentControlView.alignToView(segmentControlContainerView)

        segmentControlView.segmentControl.rx.selectedSegmentIndex.asDriver()
            .map { tabs[safe: $0] ?? tabs.first }
            .drive(with: self) { owner, tab in
                owner.courierView.isHidden = tab != .courier
                owner.officeView.isHidden = tab != .office
            }
            .disposed(by: disposeBag)
    }

    private func bind() {
        let input = AddressConfirmationViewModel.Input(
            confirmByCourierTapped: courierView.rx.requestButtonTapped.asDriverOnErrorJustComplete(),
            confirmInOfficeTrigger: officeView.rx.doSoButtonTapped.asDriverOnErrorJustComplete(),
            backTrigger: fakeNavBar.rx.backButtonTap.asDriver()
        )
        
        let output = viewModel.transform(input)
        
        output.isLoading
            .debounce(.milliseconds(25))
            .drive(
                onNext: { [weak self] isLoading in
                    self?.updateLoader(isEnabled: isLoading, detailText: nil)
                }
            )
            .disposed(by: disposeBag)

        output.offices
            .drive(
                onNext: { [weak self] offices in
                    self?.officeView.setOffices(offices: offices)
                }
            )
            .disposed(by: disposeBag)

        output.deliveryTabsConfig
            .drive(
                onNext: { [weak self] config in
                    self?.updateUI(with: config)
                }
            )
            .disposed(by: disposeBag)
    }
    
}
