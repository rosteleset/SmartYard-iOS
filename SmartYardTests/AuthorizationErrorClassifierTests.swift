//
//  AuthorizationErrorClassifierTests.swift
//  SmartYardTests
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation
import XCTest

final class AuthorizationErrorClassifierTests: XCTestCase {
    func testLoginDenialPrefersNestedReasonToGenericMessage() throws {
        let rejection = try XCTUnwrap(
            LoginRejection(
                status: 403,
                data: Data(#"{"message":"Forbidden","data":{"error":" Device limit "}}"#.utf8)
            )
        )
        XCTAssertFalse(rejection.isPinError)
        XCTAssertEqual(rejection.localizedDescription, "Device limit")
        XCTAssertEqual((rejection as NSError).code, 403)
    }

    func testPinAndAttemptErrorsKeepTheServerMessage() throws {
        let data = Data(#"{"message":"No attempts left","data":false}"#.utf8)
        let rejection = try XCTUnwrap(
            LoginRejection(
                status: 403,
                data: data
            )
        )
        XCTAssertTrue(rejection.isPinError)
        XCTAssertEqual(rejection.reason, "No attempts left")
        for code in [401, 500] {
            let other = LoginRejection(
                status: code,
                data: data
            )
            XCTAssertNil(other)
        }
    }

    func testCodeLimitUsesServerDeadlineWithoutExtendingItOnRetry() {
        let destination = CodeRequestLimiter.Destination(
            backend: "one",
            phone: "123"
        )
        let limiter = CodeRequestLimiter()
        let now = Date()
        for delay in [15.0, 120.0] {
            let expected = now.addingTimeInterval(delay)
            let deadline = limiter.recordLimit(
                for: destination,
                retryAfter: String(Int(delay)),
                now: now
            )
            XCTAssertEqual(deadline, expected)
            let before = limiter.deadline(
                for: destination,
                now: expected.addingTimeInterval(-0.1)
            )
            XCTAssertEqual(before, expected)
            let after = limiter.deadline(
                for: destination,
                now: expected
            )
            XCTAssertNil(after)
        }
    }

    func testCodeLimitFallbackIsScopedToProviderAndPhone() {
        let limiter = CodeRequestLimiter()
        let now = Date()
        for header in [nil, "", "-5", "invalid"] {
            let deadline = limiter.recordLimit(
                for: .init(backend: "one", phone: "123"),
                retryAfter: header,
                now: now
            )
            XCTAssertEqual(deadline, now.addingTimeInterval(60))
            XCTAssertNil(limiter.deadline(for: .init(backend: "two", phone: "123")))
            XCTAssertNil(limiter.deadline(for: .init(backend: "one", phone: "456")))
        }
    }

    func testCode401IsUnauthorized() {
        let error = NSError(domain: "Backend", code: 401)

        XCTAssertTrue(AuthorizationErrorClassifier.isUnauthorized(error))
    }

    func testCurrentBehaviorIgnoresErrorDomain() {
        let error = NSError(domain: NSURLErrorDomain, code: 401)

        XCTAssertTrue(AuthorizationErrorClassifier.isUnauthorized(error))
    }

    func testAnotherCodeIsNotUnauthorized() {
        let error = NSError(domain: "Backend", code: 403)

        XCTAssertFalse(AuthorizationErrorClassifier.isUnauthorized(error))
    }

    func testUnauthorizedErrorTriggersHandlerAndIsNotForwarded() {
        var handlerCallCount = 0

        let forwardedError = AuthorizationErrorClassifier.errorToForward(
            NSError(domain: "Backend", code: 401),
            onUnauthorized: { handlerCallCount += 1 }
        )

        XCTAssertNil(forwardedError)
        XCTAssertEqual(handlerCallCount, 1)
    }

    func testAnotherErrorIsForwardedWithoutTriggeringHandler() throws {
        let error = NSError(domain: "Backend", code: 403)
        var handlerCallCount = 0

        let forwardedError = AuthorizationErrorClassifier.errorToForward(
            error,
            onUnauthorized: { handlerCallCount += 1 }
        )

        XCTAssertEqual(try XCTUnwrap(forwardedError as NSError?).code, 403)
        XCTAssertEqual(handlerCallCount, 0)
    }
}
