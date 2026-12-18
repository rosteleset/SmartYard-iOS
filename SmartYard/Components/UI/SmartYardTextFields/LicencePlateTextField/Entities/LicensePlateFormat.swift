//
//  LicensePlateFormat.swift
//  SmartYard
//
//  Created by Александр Попов on 15.07.2025.
//  Copyright © 2025 Sesameware. All rights reserved.
//

enum LicensePlateFormat {
    case russia       // А123ВС77
    case belarus      // 1234 AB-7 или AB 1234-7
    case armenia      // 12 AB 345 или 123 AB 45
    case kazakhstan   // 123ABC01
    case uzbekistan   // 01A123AA
    case bulgaria     // CA1234AB
}

extension LicensePlateFormat {
    static let keyboardFormats: [LicensePlateFormat] = [.russia, .belarus, .armenia]

    var keyboardLetters: String {
        switch self {
        case .russia: return "АВЕКМНОРСТУХ"
        case .belarus: return "ABEKMHOPCTIX"
        case .armenia: return "QWERTYUIOPASDFGHJKLZXCVBNM"
        case .kazakhstan, .uzbekistan, .bulgaria: return "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        }
    }

    // В обоих форматах позицию пары букв определяет первый неоднозначный символ.
    func letterPositions(in input: String) -> Range<Int> {
        if self == .armenia {
            return input.dropFirst(2).first?.isNumber == true ? 3..<5 : 2..<4
        }
        return input.first?.isLetter == true ? 0..<2 : 4..<6
    }

    var flag: String {
        switch self {
        case .russia: return "🇷🇺"
        case .belarus: return "🇧🇾"
        case .armenia: return "🇦🇲"
        case .kazakhstan: return "🇰🇿"
        case .uzbekistan: return "🇺🇿"
        case .bulgaria: return "🇧🇬"
        }
    }

    var countryCode: String {
        switch self {
        case .russia: return "ru"
        case .belarus: return "by"
        case .armenia: return "am"
        case .kazakhstan: return "kz"
        case .uzbekistan: return "uz"
        case .bulgaria: return "bg"
        }
    }
}
