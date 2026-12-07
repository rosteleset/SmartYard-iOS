// Created by Александр Попов. Copyright © 2026 Sesameware.

import Foundation
import Security
import WebKit

struct PaymentWebViewSecurity {
    private let origin: URLComponents?

    init(paymentURL: URL?) {
        guard let paymentURL,
              let paymentComponents = URLComponents(url: paymentURL, resolvingAgainstBaseURL: false),
              let scheme = paymentComponents.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = paymentComponents.host?.lowercased(), !host.isEmpty else {
            origin = nil
            return
        }

        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        let defaultPort = scheme == "https" ? 443 : 80
        if paymentComponents.port != defaultPort {
            components.port = paymentComponents.port
        }
        origin = components
    }

    func bearerTokenScript(accessToken: String) -> WKUserScript? {
        guard let origin = origin?.string,
              let encodedOrigin = try? JSONEncoder().encode(origin),
              let encodedToken = try? JSONEncoder().encode(accessToken),
              let originLiteral = String(bytes: encodedOrigin, encoding: .utf8),
              let tokenLiteral = String(bytes: encodedToken, encoding: .utf8) else { return nil }

        let source = """
        if (window.location.origin === \(originLiteral)) {
            window.bearerToken = function() { return \(tokenLiteral); };
        }
        """
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }

    func allowsBridge(_ frame: WKFrameInfo) -> Bool {
        let frameOrigin = frame.securityOrigin
        guard frame.isMainFrame,
              let origin, let scheme = origin.scheme,
              frameOrigin.protocol == scheme,
              frameOrigin.host.lowercased() == origin.encodedHost else { return false }

        let defaultPort = scheme == "https" ? 443 : 80
        let framePort = frameOrigin.port == 0 ? defaultPort : frameOrigin.port
        return framePort == (origin.port ?? defaultPort)
    }

    @MainActor
    static func sendAppAvailability(_ result: Bool, url: URL, frame: WKFrameInfo, in webView: WKWebView) {
        webView.callAsyncJavaScript(
            "window.SmartYardWebExt_service_func?.(url, result);",
            arguments: ["url": url.absoluteString, "result": result],
            in: frame,
            in: .page,
            completionHandler: nil
        )
    }

    static let challengeSelector = #selector(
        WKNavigationDelegate.webView(_:didReceive:completionHandler:)
    )

    static func respond(
        to challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let protectionSpace = challenge.protectionSpace
        guard protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        guard let serverTrust = protectionSpace.serverTrust,
              allowsCustomTrust(for: protectionSpace.host) else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard challenge.previousFailureCount == 0 else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        let host = protectionSpace.host
        DispatchQueue.global(qos: .userInitiated).async {
            let disposition: URLSession.AuthChallengeDisposition
            let credential: URLCredential?
            if SecTrustEvaluateWithError(serverTrust, nil) {
                disposition = .performDefaultHandling
                credential = nil
            } else if let trust = evaluateWithPaymentRoot(serverTrust, host: host) {
                disposition = .useCredential
                credential = URLCredential(trust: trust)
            } else {
                disposition = .cancelAuthenticationChallenge
                credential = nil
            }
            DispatchQueue.main.async {
                completionHandler(disposition, credential)
            }
        }
    }

    static func allowsCustomTrust(for host: String) -> Bool {
        let lowercaseHost = host.lowercased()
        let normalizedHost = lowercaseHost.hasSuffix(".") ? String(lowercaseHost.dropLast()) : lowercaseHost
        return paymentDomains.contains { normalizedHost == $0 || normalizedHost.hasSuffix(".\($0)") }
    }

    private static func evaluateWithPaymentRoot(_ serverTrust: SecTrust, host: String) -> SecTrust? {
        guard let certificates,
              let chain = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate],
              !chain.isEmpty else { return nil }

        var originalPolicies: CFArray?
        guard SecTrustCopyPolicies(serverTrust, &originalPolicies) == errSecSuccess,
              let originalPolicies = originalPolicies as? [SecPolicy] else { return nil }

        let policies = originalPolicies + [SecPolicyCreateSSL(true, host as CFString)]
        let candidates = chain + certificates.intermediates
        var trust: SecTrust?
        guard SecTrustCreateWithCertificates(candidates as CFArray, policies as CFArray, &trust) == errSecSuccess,
              let trust,
              SecTrustSetAnchorCertificates(trust, [certificates.root] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else { return nil }

        return trust
    }

    private static let certificates: (root: SecCertificate, intermediates: [SecCertificate])? = {
        guard let root = loadCertificate("russian_trusted_root_ca"),
              let intermediate = loadCertificate("russian_trusted_sub_ca"),
              let intermediate2024 = loadCertificate("russian_trusted_sub_ca_2024") else { return nil }
        return (root, [intermediate, intermediate2024])
    }()

    private static func loadCertificate(_ name: String) -> SecCertificate? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "cer", subdirectory: "PaymentCertificates"),
              let data = try? Data(contentsOf: url) else { return nil }
        return SecCertificateCreateWithData(nil, data as CFData)
    }

    // Keep this list in sync with Android's payment domain-config in network_security_config.xml.
    private static let paymentDomains = [
        "nspk.ru", "mironline.ru", "privetmir.ru",
        "sberbank.ru", "sber.ru", "tbank.ru", "tinkoff.ru", "vtb.ru", "bm.ru", "alfabank.ru",
        "gazprombank.ru", "gpb.ru", "psbank.ru", "rshb.ru", "sovcombank.ru", "mtsbank.ru",
        "uralsib.ru", "bspb.ru", "rsb.ru", "pochtabank.ru", "raiffeisen.ru", "ozon.ru", "yandex.ru",
        "yookassa.ru", "yoomoney.ru", "cloudpayments.ru", "robokassa.ru", "paykeeper.ru", "paymaster.ru",
        "best2pay.net", "best2pay.ru", "cft.ru", "cardstandard.ru", "multicarta.ru", "koronapay.com", "bpc.ru"
    ]
}
