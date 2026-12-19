/// Serializes changes from the server, permissions and the settings screen.
/// A newer configuration supersedes pending work before the next SDK call.
@MainActor
public final class BluetoothSession {
    public struct Configuration: Equatable {
        let key: String
        public let distance: Int
        public let automatic: Bool

        public init(key: String, distance: Int, automatic: Bool) {
            self.key = key
            self.distance = distance
            self.automatic = automatic
        }
    }

    public enum Failure: Error { case unavailable }

    private let device: BluetoothDevice
    private var requested: Configuration?
    private var installedKey: String?
    private var distance: Int?
    private var resetting = false
    private var busy = false
    private var inBackground = false

    public var onFailure: ((Error) -> Void)?
    public var onReady: (() -> Void)?

    public var appliedConfiguration: Configuration? {
        guard !resetting, let installedKey, let distance else { return nil }
        return Configuration(key: installedKey, distance: distance, automatic: device.isAutomaticOpeningEnabled)
    }

    public init(device: BluetoothDevice) {
        self.device = device
    }

    public func requestPermissions() throws {
        try device.requestPermissions()
    }

    public func apply(_ configuration: Configuration?) {
        if requested?.key != configuration?.key, requested != nil {
            resetting = true
        }
        requested = configuration
        synchronize()
    }

    public func open() async throws {
        guard !busy, !resetting, let requested, installedKey == requested.key else {
            throw Failure.unavailable
        }
        busy = true
        defer {
            busy = false
            synchronize()
        }
        try await device.open()
    }

    public func didEnterBackground() {
        inBackground = true
        if !resetting { device.didEnterBackground() }
    }

    public func willEnterForeground() {
        inBackground = false
        if resetting {
            synchronize()
        } else {
            device.willEnterForeground()
        }
    }

    private func synchronize() {
        guard !busy else { return }
        busy = true
        Task { await reconcile() }
    }

    private func reconcile() async {
        while true {
            let current = requested
            do {
                if resetting {
                    try await device.reset()
                    installedKey = nil
                    distance = nil
                    resetting = false
                    continue
                }
                guard let current else {
                    busy = false
                    return
                }
                if appliedConfiguration == current {
                    busy = false
                    onReady?()
                    return
                }
                try await applyNextChange(current)
            } catch {
                if requested != current { continue }
                if !resetting, let appliedConfiguration { requested = appliedConfiguration }
                busy = false
                onFailure?(error)
                return
            }
        }
    }

    // Re-read the requested settings after each suspension, including key revocation.
    private func applyNextChange(_ current: Configuration) async throws {
        if installedKey != current.key {
            try await device.setKeys([current.key])
            installedKey = current.key
            if inBackground && !resetting { device.didEnterBackground() }
        } else if !current.automatic && device.isAutomaticOpeningEnabled {
            try await device.setAutomaticOpening(false)
        } else if distance != current.distance {
            try await device.setDistance(current.distance)
            distance = current.distance
        } else {
            try await device.setAutomaticOpening(current.automatic)
        }
    }
}
