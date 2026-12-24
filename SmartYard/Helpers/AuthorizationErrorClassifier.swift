//
//  AuthorizationErrorClassifier.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import Foundation

enum AuthorizationErrorClassifier {
    static func isUnauthorized(_ error: Error) -> Bool {
        return (error as NSError).code == 401
    }

    static func errorToForward(
        _ error: Error,
        onUnauthorized: () -> Void
    ) -> Error? {
        guard isUnauthorized(error) else {
            return error
        }

        onUnauthorized()

        return nil
    }
}

struct LoginRejection: LocalizedError, CustomNSError {
    let reason: String
    let isPinError: Bool

    var errorCode: Int { 403 }
    var errorDescription: String? { reason }
    var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: reason] }

    init?(
        status: Int,
        data: Data
    ) {
        guard status == 403,
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // finishLogin sends a nested reason; confirmCode sends a top-level PIN or attempt-limit message.
        let details = body["data"] as? [String: Any]
        let denial = (details?["error"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = (body["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let denial, !denial.isEmpty {
            reason = denial
            isPinError = false
        } else if let message, !message.isEmpty {
            reason = message
            isPinError = true
        } else {
            return nil
        }
    }
}

final class CodeRequestLimiter {
    struct Destination: Hashable {
        let backend: String
        let phone: String
    }

    static let defaultDelay: TimeInterval = 60
    static let deadlineKey = "codeRequestRetryDeadline"
    private let lock = NSLock()
    private var deadlines: [Destination: Date] = [:]

    func deadline(
        for destination: Destination,
        now: Date = Date()
    ) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        deadlines = deadlines.filter { $0.value > now }
        return deadlines[destination]
    }

    func recordLimit(
        for destination: Destination,
        retryAfter: String?,
        now: Date = Date()
    ) -> Date {
        let seconds = retryAfter
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { UInt32($0) }
            .map { TimeInterval($0) } ?? Self.defaultDelay
        let deadline = now.addingTimeInterval(seconds)
        lock.lock()
        defer { lock.unlock() }
        deadlines[destination] = deadline
        return deadline
    }
}
