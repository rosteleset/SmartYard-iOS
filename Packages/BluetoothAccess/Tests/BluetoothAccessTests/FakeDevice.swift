@testable import BluetoothAccess

@MainActor
final class FakeDevice: BluetoothDevice {
    let isAvailable = true
    var isAutomaticOpeningEnabled = false
    var events = [String]()
    var afterInstall: (() -> Void)?
    var stop: (() -> Void)?
    var failNextSwitch = false

    func requestPermissions() { events.append("permissions") }
    func setKeys(_ keys: [String]) async throws {
        events.append("install")
        afterInstall?()
    }
    func setDistance(_ distance: Int) async throws { events.append("distance \(distance)") }
    func setAutomaticOpening(_ enabled: Bool) async throws {
        if failNextSwitch {
            failNextSwitch = false
            throw BluetoothSession.Failure.unavailable
        }
        isAutomaticOpeningEnabled = enabled
        events.append(enabled ? "start" : "stop")
    }
    func open() async throws { events.append("send") }
    func reset() async throws {
        events.append("reset")
        isAutomaticOpeningEnabled = false
        stop?()
    }
    func didEnterBackground() { events.append("background") }
    func willEnterForeground() { events.append("foreground") }
}
