//
//  LicensePlateFormatter.swift
//  SmartYard
//
//  Created by Александр Попов on 16.07.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

enum LicencePlateFormatter {
    
    static func format(text: String, format: LicensePlateFormat) -> String {
        let chars = Array(text.uppercased())
        
        switch format {
        case .russia:
            return formatRussia(chars)
        case .belarus:
            return formatBelarus(chars)
        case .armenia:
            let letters = format.letterPositions(in: text)
            var result = ""
            for (index, char) in chars.enumerated() {
                if index == letters.lowerBound || index == letters.upperBound { result.append(" ") }
                result.append(char)
            }
            return result
        case .kazakhstan:
            return formatKazakhstan(chars)
        case .uzbekistan:
            return formatUzbekistan(chars)
        case .bulgaria:
            return formatBulgaria(chars)
        }
    }

    static func unformat(text: String) -> String {
        return text.replacingOccurrences(of: " ", with: "")
                   .replacingOccurrences(of: "-", with: "")
    }

    // MARK: Россия: А 123 BC 77
    private static func formatRussia(_ chars: [Character]) -> String {
        var result = ""
        for (index, char) in chars.enumerated() {
            if index == 1 || index == 4 || index == 6 { result.append(" ") }
            result.append(char)
        }
        return result
    }

    // MARK: Беларусь: 1234 AB-7 или AB 1234-7
    private static func formatBelarus(_ chars: [Character]) -> String {
        let spaceIndex = chars.first?.isLetter == true ? 2 : 4
        var result = ""
        for (index, char) in chars.enumerated() {
            if index == spaceIndex { result.append(" ") }
            if index == 6 { result.append("-") }
            result.append(char)
        }
        return result
    }

    // MARK: Казахстан: 123 ABC 01
    private static func formatKazakhstan(_ chars: [Character]) -> String {
        var result = ""
        for (index, char) in chars.enumerated() {
            if index == 3 || index == 6 { result.append(" ") }
            result.append(char)
        }
        return result
    }

    // MARK: Узбекистан: 10 A 456 AB
    private static func formatUzbekistan(_ chars: [Character]) -> String {
        var result = ""
        for (index, char) in chars.enumerated() {
            if index == 2 || index == 3 || index == 6 { result.append(" ") }
            result.append(char)
        }
        return result
    }

    // MARK: Болгария: CA 1234 AB
    private static func formatBulgaria(_ chars: [Character]) -> String {
        var result = ""
        for (index, char) in chars.enumerated() {
            if index == 2 || index == 6 { result.append(" ") }
            result.append(char)
        }
        return result
    }
}
