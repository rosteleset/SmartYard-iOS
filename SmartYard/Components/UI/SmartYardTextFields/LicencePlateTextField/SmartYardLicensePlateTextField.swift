//
//  SmartYardLicensePlateTextField.swift
//  SmartYard
//
//  Created by Александр Попов on 22.06.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

import UIKit
import RxSwift
import RxCocoa
import PMNibLinkableView

class SmartYardLicensePlateTextField: UITextField, HasDisposeBag {
    
    private lazy var licencePlateKeyboard = LicencePlateKeyboardView.loadFromNib()
        
    override var inputView: UIView? {
        get { licencePlateKeyboard }
        set { }
    }
        
    var shareButtonTapped: Driver<Void> {
        licencePlateKeyboard.rx.shareButtonTapped.asDriver()
    }
    
    private var formConfirmationAllowed = true

    var countryCode: String { licencePlateKeyboard.currentCountryMode.countryCode }

    var hasCompleteNumber: Bool {
        LicencePlateValidator.isCompleteInput(
            rawText,
            format: licencePlateKeyboard.currentCountryMode
        )
    }

    func setKeyboardActionTitle(_ title: String) {
        licencePlateKeyboard.actionButton.setTitleForAllStates(title)
    }

    func setFormConfirmationAllowed(_ allowed: Bool) {
        formConfirmationAllowed = allowed
        updateKeyboardKeys(for: rawText)
    }

    func setAvailableFormats(_ formats: [LicensePlateFormat]) {
        licencePlateKeyboard.setAvailableFormats(formats)
        if let first = formats.first, !formats.contains(licencePlateKeyboard.currentCountryMode), rawText.isEmpty {
            licencePlateKeyboard.selectCountry(first)
        }
    }

    func configure(number: String, format: LicensePlateFormat) {
        licencePlateKeyboard.selectCountry(format)
        applyInput(number.normalizedPlateInput(for: format))
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        delegate = self
        bind()
    }

    private var rawText: String { LicencePlateFormatter.unformat(text: text ?? "") }

    private func bind() {
        updateKeyboardKeys(for: "")
        licencePlateKeyboard.onCountryChanged = { [weak self] in
            guard let self else { return }
            switch licencePlateKeyboard.currentCountryMode {
            case .armenia: placeholder = L10n.Settings.ShareCar.armeniaPlatePlaceholder
            case .belarus: placeholder = L10n.Settings.ShareCar.belarusPlatePlaceholder
            default: placeholder = L10n.Settings.ShareCar.platePlaceholder
            }
            applyInput("")
        }
        licencePlateKeyboard.onKeyPressed = { [weak self] key in
            guard let self else { return }
            applyInput(rawText + key)
        }
        licencePlateKeyboard.onDeletePressed = { [weak self] in
            guard let self, !rawText.isEmpty else { return }
            applyInput(String(rawText.dropLast()))
        }
    }

    private func applyInput(_ input: String) {
        let format = licencePlateKeyboard.currentCountryMode
        guard LicencePlateValidator.isValidPartialInput(input, format: format) else { return }
        text = LicencePlateFormatter.format(text: input, format: format)
        updateKeyboardKeys(for: input)
        sendActions(for: .editingChanged)
    }

    private func updateKeyboardKeys(for rawText: String) {
        let allowed = LicencePlateValidator.allowedCharacters(
            for: rawText,
            format: licencePlateKeyboard.currentCountryMode
        )
        licencePlateKeyboard.setEnabledKeys(letters: allowed.letters, digits: allowed.digits)

        let isComplete = LicencePlateValidator.isCompleteInput(
            rawText,
            format: licencePlateKeyboard.currentCountryMode
        )
        licencePlateKeyboard.setShareButton(enabled: isComplete && formConfirmationAllowed)
    }

}

extension SmartYardLicensePlateTextField: UITextFieldDelegate {
    
    func textField(
        _ textField: UITextField,
        shouldChangeCharactersIn range: NSRange,
        replacementString string: String
    ) -> Bool {
        let current = textField.text ?? ""
        guard let selection = Range(range, in: current) else { return false }
        let updated = current.replacingCharacters(in: selection, with: string)
        let input = updated.normalizedPlateInput(for: licencePlateKeyboard.currentCountryMode)
        applyInput(input)
        return false
    }
    
}
