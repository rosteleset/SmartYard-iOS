// Created by Александр Попов. Copyright © 2026 Sesameware.

import Foundation

extension String {
    private static let plateToLatin: [Character: Character] = [
        "А": "A", "В": "B", "Е": "E", "К": "K",
        "М": "M", "Н": "H", "О": "O", "Р": "P",
        "С": "C", "Т": "T", "У": "Y", "Х": "X", "І": "I"
    ]
    private static let plateToCyrillic = Dictionary(uniqueKeysWithValues: plateToLatin.map { ($1, $0) })

    func normalizedPlateInput(for format: LicensePlateFormat) -> String {
        let latin = latinPlateNumber
        guard format == .russia else { return latin }
        return String(latin.map { Self.plateToCyrillic[$0] ?? $0 })
    }

    private var latinPlateNumber: String {
        let characters = uppercased().filter { !$0.isWhitespace && $0 != "-" }
        return String(characters.map { Self.plateToLatin[$0] ?? $0 })
    }

    /// Номер без разделителей, в латинице для LPRS.
    var standardizedCarNumber: String {
        let number = latinPlateNumber
        if LicencePlateValidator.isCompleteInput(number, format: .belarus)
            || LicencePlateValidator.isCompleteInput(number, format: .armenia) {
            return number
        }
        let pattern = #"^[A-Z]\d{3}[A-Z]{2}\d{2,3}$"#
        return number.range(of: pattern, options: .regularExpression) == nil ? self : number
    }

    var displayCarNumber: String {
        let number = latinPlateNumber
        for format in [LicensePlateFormat.belarus, .armenia] where LicencePlateValidator.isCompleteInput(number, format: format) {
            return LicencePlateFormatter.format(text: number, format: format)
        }
        let russian = normalizedPlateInput(for: .russia)
        guard LicencePlateValidator.isValidPartialInput(russian, format: .russia),
              LicencePlateValidator.isCompleteInput(russian, format: .russia) else { return self }
        return LicencePlateFormatter.format(text: russian, format: .russia)
    }
}
