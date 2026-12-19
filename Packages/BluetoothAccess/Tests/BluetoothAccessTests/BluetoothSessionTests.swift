import XCTest
@testable import BluetoothAccess

@MainActor
final class BluetoothSessionTests: XCTestCase {
    func testFailedStopKeepsActualStateAndAllowsRetry() async {
        let device = FakeDevice()
        let session = BluetoothSession(device: device)
        let started = expectation(description: "Started")
        session.onReady = { started.fulfill() }
        session.apply(.init(key: "sample", distance: 45, automatic: true))
        await fulfillment(of: [started], timeout: 2)

        let stopped = expectation(description: "Stopped")
        let manual = BluetoothSession.Configuration(key: "sample", distance: 45, automatic: false)
        session.onReady = { stopped.fulfill() }
        session.onFailure = { [weak session] _ in
            XCTAssertEqual(session?.appliedConfiguration?.automatic, true)
            session?.apply(manual)
        }
        device.failNextSwitch = true
        session.apply(manual)
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertEqual(session.appliedConfiguration, manual)
    }

    func testLatestRangeWinsWhileInstalling() async {
        let device = FakeDevice()
        let session = BluetoothSession(device: device)
        let ready = expectation(description: "Applied")
        session.onReady = { ready.fulfill() }
        device.afterInstall = { [weak session] in
            for value in [16, 48, 73] {
                session?.apply(.init(key: "sample", distance: value, automatic: true))
            }
        }
        session.apply(.init(key: "sample", distance: 50, automatic: true))
        await fulfillment(of: [ready], timeout: 2)
        XCTAssertEqual(device.events, ["install", "distance 73", "start"])
        XCTAssertEqual(session.appliedConfiguration?.distance, 73)
    }

    func testControlsUseOneSessionAndDoNotRestartOnRefresh() async throws {
        let device = FakeDevice()
        let session = BluetoothSession(device: device)
        try session.requestPermissions()
        func apply(_ value: Int, _ automatic: Bool) async {
            let ready = expectation(description: "Applied")
            session.onReady = { ready.fulfill() }
            session.apply(.init(key: "sample", distance: value, automatic: automatic))
            await fulfillment(of: [ready], timeout: 2)
            session.onReady = nil
        }
        await apply(1, true)
        await apply(1, true)
        await apply(100, true)
        await apply(100, false)
        try await session.open()
        session.didEnterBackground()
        session.willEnterForeground()
        XCTAssertEqual(device.events, [
            "permissions", "install", "distance 1", "start", "distance 100", "stop", "send", "background", "foreground"
        ])
    }

    func testRevocationDuringInstallDoesNotEnableOpening() async {
        let device = FakeDevice()
        let session = BluetoothSession(device: device)
        let reset = expectation(description: "Reset")
        device.stop = { reset.fulfill() }
        device.afterInstall = { [weak session] in session?.apply(nil) }
        session.apply(.init(key: "sample", distance: 50, automatic: true))
        await fulfillment(of: [reset], timeout: 2)
        XCTAssertEqual(device.events, ["install", "reset"])
        do {
            try await session.open()
            XCTFail("Revoked key must not send")
        } catch { XCTAssertTrue(error is BluetoothSession.Failure) }
    }
}
