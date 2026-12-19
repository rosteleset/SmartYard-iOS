@MainActor
public protocol BluetoothDevice: AnyObject {
    var isAvailable: Bool { get }
    var isAutomaticOpeningEnabled: Bool { get }

    func requestPermissions() throws
    func setKeys(_ keys: [String]) async throws
    func setDistance(_ distance: Int) async throws
    func setAutomaticOpening(_ enabled: Bool) async throws
    func open() async throws
    func reset() async throws
    func didEnterBackground()
    func willEnterForeground()
}
