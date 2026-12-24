//
//  ServiceIsActivatedViewController.swift
//  SmartYard
//
//  Created by admin on 11/02/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import RxSwift
import RxCocoa
import JGProgressHUD

final class ServiceIsActivatedViewController: BaseViewController, LoaderPresentable {

    @IBOutlet private weak var titleLabel: UILabel!
    @IBOutlet private weak var closeButton: CircleIconControl!
    @IBOutlet private weak var changePlanButton: BlueButton!
    @IBOutlet private weak var backgroundView: UIView!
    @IBOutlet private weak var changePlanHintLabel: UILabel!
    private let viewModel: ServiceIsActivatedViewModel
    
    var loader: JGProgressHUD?
    
    init(viewModel: ServiceIsActivatedViewModel) {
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
        titleLabel.text = L10n.Services.Status.Activated.serviceActivated
        changePlanButton.isHidden = !viewModel.canChange
        changePlanHintLabel.isHidden = !viewModel.canChange
        changePlanHintLabel.text = L10n.Services.Status.Activated.changePlanHint
        changePlanButton.setTitle(L10n.Services.Status.Activated.changePlanButton, for: .normal)
        closeButton.apply(style: .Close.blue)
    }
    
    private func bind() {
        let dismissGesture = UITapGestureRecognizer()
        dismissGesture.cancelsTouchesInView = false
        backgroundView.addGestureRecognizer(dismissGesture)
        
        let dismissTrigger = Driver.merge(
            dismissGesture.rx.event.asDriver().mapToVoid(),
            closeButton.rx.tap.asDriver()
        )
        
        let input = ServiceIsActivatedViewModel.Input(
            dismissTrigger: dismissTrigger,
            changePlanTrigger: changePlanButton.rx.tap.asDriver()
        )
        
        let output = viewModel.transform(input)
        
        output.service
            .drive(
                onNext: { [weak self] service in
                    let text = String.localizedStringWithFormat(
                        L10n.Services.Status.Activated.titleFormat,
                        "\(service.localizedTitle)"
                    )
                    self?.titleLabel.text = text
                }
            )
            .disposed(by: disposeBag)
        
        output.isLoading
            .debounce(.milliseconds(25))
            .drive(
                onNext: { [weak self] isLoading in
                    if isLoading {
                        self?.view.endEditing(true)
                    }
                    let text = L10n.Services.Request.createButton
                    self?.updateLoader(isEnabled: isLoading, detailText: text)
                }
            )
            .disposed(by: disposeBag)
    }
    
}
