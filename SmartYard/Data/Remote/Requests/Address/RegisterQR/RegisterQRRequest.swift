//
//  RegisterQRRequest.swift
//  SmartYard
//
//  Created by admin on 23/03/2020.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import Foundation

struct RegisterQRRequest {
    let accessToken: String
    let qr: String
    let backendURL: URL

    init(accessToken: String, qr: String, backendURL: String) throws {
        guard let backend = URL(string: backendURL), let host = backend.host, !host.isEmpty else {
            throw URLError(.badURL)
        }

        // The in-app scanner also accepts codes without a URL.
        let code = qr.trimmingCharacters(in: .whitespacesAndNewlines)
        if code.contains("://") || code.hasPrefix("//") {
            guard let link = URLComponents(string: code),
                  link.host?.lowercased() == host.lowercased(),
                  link.user == nil, link.password == nil else {
                throw NSError.APIWrapperError.qrRegistrationFailed(reason: L10n.Address.QRCode.wrongOperator)
            }
        }
        self.backendURL = backend
        self.accessToken = accessToken
        self.qr = qr
    }

    var requestParameters: [String: Any] {
        ["QR": qr]
    }
}
