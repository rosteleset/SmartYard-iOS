import CoreBluetooth
import CoreLocation

@MainActor
final class SYBluetoothAvailabilityStore: NSObject, @preconcurrency CBPeripheralManagerDelegate,
    @preconcurrency CLLocationManagerDelegate {
    enum Warning: String {
        case bluetoothOff
        case accessDenied
        case locationDenied
    }

    enum Status: Equatable {
        case checking
        case ready
        case blocked(Warning)
    }

    var onChange: ((Status) -> Void)?
    private var peripheral: CBPeripheralManager?
    private var location: CLLocationManager?

    func refresh() {
        if location == nil {
            location = CLLocationManager()
            location?.delegate = self
        }
        if peripheral == nil, CBManager.authorization == .allowedAlways {
            peripheral = CBPeripheralManager(
                delegate: self,
                queue: .main,
                options: [CBPeripheralManagerOptionShowPowerAlertKey: false]
            )
        }
        onChange?(status)
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        onChange?(status)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onChange?(status)
    }

    private var status: Status {
        switch CBManager.authorization {
        case .denied, .restricted: return .blocked(.accessDenied)
        case .notDetermined: return .checking
        case .allowedAlways: break
        @unknown default: return .checking
        }
        switch peripheral?.state {
        case .poweredOff: return .blocked(.bluetoothOff)
        case .unauthorized, .unsupported: return .blocked(.accessDenied)
        case .poweredOn: break
        default: return .checking
        }
        switch location?.authorizationStatus {
        case .denied, .restricted: return .blocked(.locationDenied)
        case .authorizedAlways, .authorizedWhenInUse: return .ready
        default: return .checking
        }
    }
}
