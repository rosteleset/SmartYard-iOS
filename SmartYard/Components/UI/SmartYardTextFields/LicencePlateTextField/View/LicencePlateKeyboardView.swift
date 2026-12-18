//
//  LicencePlateKeyboardView.swift
//  SmartYard
//
//  Created by Александр Попов on 22.06.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

import UIKit
import PMNibLinkableView
import SnapKit
import RxSwift
import RxCocoa

final class LicencePlateKeyboardView: PMNibLinkableView {
    
    // MARK: - Outlets

    @IBOutlet private(set) var digitButtons: [UIButton]!
    @IBOutlet private weak var upperRows: UIStackView!
    @IBOutlet private weak var middleRow: UIStackView!
    @IBOutlet private weak var bottomLetters: UIStackView!
    @IBOutlet private(set) weak var actionButton: UIButton!
    @IBOutlet private(set) weak var deleteButton: UIButton!
    @IBOutlet private(set) weak var countryButton: UIButton!
    
    // MARK: - Properties
    
    private let topRow = UIStackView.horizontal(spacing: 6)
    private var additionalKeys: [UIButton] = []
    private var letterButtons: [UIButton] {
        let rows: [UIStackView] = [topRow, middleRow, bottomLetters]
        return rows.flatMap { $0.arrangedSubviews }.compactMap { $0 as? UIButton }.filter { $0 !== deleteButton }
    }

    private var allButtons: [UIButton] {
        letterButtons + digitButtons + [deleteButton, actionButton]
    }
        
    var onDeletePressed: (() -> Void)?
    var onKeyPressed: ((String) -> Void)?
    var onCountryChanged: (() -> Void)?

    private var availableFormats: [LicensePlateFormat] = [.russia]
    
    private(set) var currentCountryMode: LicensePlateFormat = .russia
    private let topMenuAreaHeight: CGFloat = 42
    private let keyHeight: CGFloat = 46

    override var intrinsicContentSize: CGSize {
        let rows: CGFloat = currentCountryMode == .armenia ? 4 : 3
        let height = topMenuAreaHeight + rows * (keyHeight + topRow.spacing)
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    // MARK: - Lifecycle
    
    override func awakeFromNib() {
        super.awakeFromNib()
        configureUI()

        registerForTraitChanges(
            UITraitCollection.systemTraitsAffectingColorAppearance,
            action: #selector(handleColorAppearanceChange)
        )
    }
    
    // MARK: - Public Methods
    
    func setEnabledKeys(letters: Bool, digits: Bool) {
        letterButtons.forEach { $0.isEnabled = letters }
        digitButtons.forEach { $0.isEnabled = digits }
        updateKeyColors()
    }

    func setShareButton(enabled: Bool) {
        actionButton.isEnabled = enabled
        updateActionColor()
    }

    // MARK: - Actions
    
    @objc private func buttonTapped(_ sender: UIButton) {
        guard let text = sender.title(for: .normal) else {
            return
        }
        
        switch text {
        case "⌫": onDeletePressed?()
        default: onKeyPressed?(text)
        }
    }
    
}

// MARK: - Configuration

extension LicencePlateKeyboardView {
    
    private func configureUI() {
        configureLetterRows()
        let targetsButtons = digitButtons + letterButtons + [deleteButton]
        targetsButtons.forEach {
            $0?.addTarget(
                self,
                action: #selector(buttonTapped(_:)),
                for: .touchUpInside
            )
        }
        
        actionButton.accessibilityIdentifier = "vehicle-pass.keyboard.share"
        actionButton.setTitleColor(.SYKeyboard.textKeyColor, for: .disabled)
        actionButton.setTitleColor(.white, for: .normal)
        actionButton.setTitle(L10n.Common.share, for: .normal)
        actionButton.setTitle(L10n.Common.share, for: .disabled)

        configureCountryButton()
        
        setShadow()
        setConstraints()
    }
    
    private func setShadow() {
        allButtons.forEach {
            $0.layer.shadowColor = UIColor.SYKeyboard.shadowKeyColor.cgColor
            $0.layer.shadowRadius = 6
            $0.layer.shadowOpacity = 1
            $0.layer.shadowOffset = CGSize(width: 0, height: 2)
        }
        
        countryButton.layer.shadowColor = UIColor.SYKeyboard.shadowKeyColor.cgColor
        countryButton.layer.shadowRadius = 6
        countryButton.layer.shadowOpacity = 1
        countryButton.layer.shadowOffset = CGSize(width: 0, height: 2)
    }
    
    private func configureLetterRows() {
        func makeKey() -> UIButton {
            let button = UIButton(type: .system)
            button.layer.cornerRadius = 6
            button.titleLabel?.font = .systemFont(ofSize: 20)
            return button
        }

        topRow.distribution = .fillEqually
        topRow.add((0..<10).map { _ in makeKey() })
        upperRows.insert(at: 0) { topRow }
        let rows: [UIStackView] = [middleRow, bottomLetters]
        for row in rows {
            for _ in 0..<2 {
                let key = makeKey()
                row.insert(at: 0) { key }
                additionalKeys.append(key)
            }
        }
        actionButton.titleLabel?.adjustsFontSizeToFitWidth = true
        actionButton.titleLabel?.minimumScaleFactor = 0.75
        updateLetterKeys()
    }

    private func updateLetterKeys() {
        let expanded = currentCountryMode == .armenia
        topRow.isHidden = !expanded
        additionalKeys.forEach { $0.isHidden = !expanded }
        let keys = letterButtons.filter { !$0.isHidden && $0.superview?.isHidden == false }
        for (button, letter) in zip(keys, currentCountryMode.keyboardLetters) {
            button.setTitleForAllStates(String(letter))
        }
        invalidateIntrinsicContentSize()
    }

    private func setConstraints() {
        middleRow.snp.makeConstraints { $0.height.equalTo(keyHeight) }
        digitButtons.first?.snp.makeConstraints { $0.height.equalTo(middleRow) }
        bottomLetters.snp.makeConstraints { $0.height.equalTo(middleRow) }
        topRow.snp.makeConstraints { $0.height.equalTo(keyHeight).priority(999) }
        bottomLetters.arrangedSubviews.forEach { key in
            key.snp.makeConstraints { $0.width.equalTo(deleteButton).priority(999) }
        }
    }

    private func updateKeyColors() {
        (digitButtons + letterButtons).forEach {
            $0.backgroundColor = $0.isEnabled
                ? UIColor.SYKeyboard.keyColor
                : UIColor.SYKeyboard.keyColor.withAlphaComponent(0.4)
            $0.setTitleColorForAllStates(
                $0.isEnabled ? UIColor.SYKeyboard.textKeyColor : UIColor.SYKeyboard.textKeyColor.withAlphaComponent(0.4)
            )
        }
    }

    private func updateActionColor() {
        actionButton.backgroundColor = actionButton.isEnabled
            ? .SmartYard.blue
            : UIColor.SYKeyboard.keyColor.withAlphaComponent(0.4)
        actionButton.setTitleColorForAllStates(
            actionButton.isEnabled
            ? UIColor.white
            : UIColor.SYKeyboard.textKeyColor.withAlphaComponent(0.4)
        )
    }

    private func updateAppearance() {
        updateKeyColors()
        updateActionColor()
        countryButton.backgroundColor = UIColor.SYKeyboard.keyColor
        countryButton.setTitleColorForAllStates(UIColor.SYKeyboard.textKeyColor)
        
        allButtons.forEach {
            $0.layer.shadowColor = UIColor.SYKeyboard.shadowKeyColor.cgColor
        }
        
        countryButton.layer.shadowColor = UIColor.SYKeyboard.shadowKeyColor.cgColor

    }

    private func configureCountryButton() {
        countryButton.accessibilityIdentifier = "vehicle-pass.keyboard.country"
        countryButton.backgroundColor = UIColor.SYKeyboard.keyColor
        countryButton.titleLabel?.font = .systemFont(ofSize: 20)
        countryButton.setTitleColorForAllStates(UIColor.SYKeyboard.textKeyColor)

        countryButton.showsMenuAsPrimaryAction = true
        updateCountryMenu()
    }

    func setAvailableFormats(_ formats: [LicensePlateFormat]) {
        availableFormats = formats
        updateCountryMenu()
    }

    func selectCountry(_ format: LicensePlateFormat) {
        guard format != currentCountryMode else { return }
        currentCountryMode = format
        updateLetterKeys()
        updateCountryMenu()
        onCountryChanged?()
    }

    private func updateCountryMenu() {
        let locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "ru")
        func countryName(_ format: LicensePlateFormat) -> String {
            let code = format.countryCode.uppercased()
            return locale.localizedString(forRegionCode: code) ?? code
        }
        countryButton.setTitleForAllStates(currentCountryMode.flag)
        countryButton.accessibilityLabel = countryName(currentCountryMode)
        let actions = availableFormats.map { format in
            UIAction(title: countryName(format), state: format == currentCountryMode ? .on : .off) { [weak self] _ in
                self?.selectCountry(format)
            }
        }
        countryButton.menu = UIMenu(children: actions)
    }

    @objc private func handleColorAppearanceChange() {
        updateAppearance()
    }

}

// MARK: - Helpers

extension LicencePlateKeyboardView {
    
    static func loadFromNib() -> LicencePlateKeyboardView {
        let nib = UINib(nibName: "LicencePlateKeyboardView", bundle: .main)
        guard let view = nib.instantiate(withOwner: nil).first as? LicencePlateKeyboardView else {
            fatalError("Не удалось загрузить LicencePlateKeyboardView из XIB")
        }
        return view
    }
    
}

// MARK: - Reactive extensions

extension Reactive where Base: LicencePlateKeyboardView {
    
    var shareButtonTapped: ControlEvent<Void> {
        return base.actionButton.rx.tap
    }
    
}
