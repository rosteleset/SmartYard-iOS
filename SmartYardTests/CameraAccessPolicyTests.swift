//
//  CameraAccessPolicyTests.swift
//  SmartYardTests
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import XCTest

final class CameraAccessPolicyTests: XCTestCase {
    func testOnlyPersonalTokensEnableRenewal() {
        for token in ["", "R1.", "R2.value", "legacy"] {
            XCTAssertFalse(CameraAccessPolicy.isPersonal(token))
        }
        XCTAssertTrue(CameraAccessPolicy.isPersonal("R1.a.b.c"))
    }

    func testSessionAndOperatorMustStillMatch() throws {
        let policy = try XCTUnwrap(doorPolicy(entranceId: 7))
        XCTAssertTrue(policy.isCurrent(backend: "one", sessionToken: "user"))
        XCTAssertFalse(policy.isCurrent(backend: "one", sessionToken: "another"))
        XCTAssertFalse(policy.isCurrent(backend: "one", sessionToken: nil))
        XCTAssertFalse(policy.isCurrent(backend: "two", sessionToken: "user"))
    }

    func testSameDoorphoneCanHaveMultipleEntrances() throws {
        let policy = try XCTUnwrap(doorPolicy(entranceId: 7))
        XCTAssertTrue(matches(policy, id: 1, entranceId: 7, url: "updated"))
        XCTAssertFalse(matches(policy, id: 1, entranceId: 8, url: "original"))
        XCTAssertFalse(matches(policy, id: 2, entranceId: 7, url: "original"))
        XCTAssertFalse(matches(policy, id: 1, entranceId: nil, url: "original"))
    }

    func testLegacyDoorMappingNeedsSameStream() throws {
        let policy = try XCTUnwrap(doorPolicy(entranceId: nil))
        XCTAssertTrue(matches(policy, id: 1, entranceId: nil, url: "original"))
        XCTAssertFalse(matches(policy, id: 1, entranceId: nil, url: "other"))
    }

    func testPersonalPreviewCacheIsScopedWithoutExposingTokens() throws {
        let first = try previewKey(id: 1, token: "R1.first")
        XCTAssertFalse(first.contains("R1.first"))
        XCTAssertNotEqual(first, try previewKey(id: 1, token: "R1.second"))
        XCTAssertNotEqual(first, try previewKey(id: 2, token: "R1.first"))
        XCTAssertEqual(
            try previewKey(id: 1, token: "legacy"),
            try previewKey(id: 1, token: "rotated")
        )
    }

    func testOnlyOneRetryForLoadedSelection() {
        var retry = CameraAccessPolicy.Retry()
        XCTAssertFalse(retry.beginIfNeeded(selectedId: nil, loadedId: nil))
        XCTAssertFalse(retry.beginIfNeeded(selectedId: 2, loadedId: 1))
        XCTAssertTrue(retry.beginIfNeeded(selectedId: 2, loadedId: 2))
        XCTAssertFalse(retry.beginIfNeeded(selectedId: 2, loadedId: 2))
    }

    private func doorPolicy(entranceId: Int?) -> CameraAccessPolicy? {
        CameraAccessPolicy(
            source: .door(entranceId: entranceId),
            backend: "one",
            sessionToken: "user",
            cameraToken: "R1.opaque"
        )
    }

    private func matches(
        _ policy: CameraAccessPolicy,
        id: Int,
        entranceId: Int?,
        url: String
    ) -> Bool {
        policy.matchesDoor(
            id: id,
            entranceId: entranceId,
            url: url,
            originalId: 1,
            originalURL: "original"
        )
    }

    private func previewKey(
        id: Int,
        token: String
    ) throws -> String {
        let url = try XCTUnwrap(URL(string: "https://example.test/preview.mp4?token=\(token)"))
        return CameraAccessPolicy.previewKey(
            cameraId: id,
            url: url
        )
    }
}
