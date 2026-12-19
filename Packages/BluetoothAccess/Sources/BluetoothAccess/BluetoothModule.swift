#if WITH_BLE_PROVIDER
import SmartYardBLE
#endif

public enum BluetoothModule {
    @MainActor public static var device: BluetoothDevice? {
        #if WITH_BLE_PROVIDER
        return SmartYardBLE.shared.isAvailable ? SmartYardBLE.shared : nil
        #else
        return nil
        #endif
    }

    public static func needsLocation(_ error: Error) -> Bool {
        #if WITH_BLE_PROVIDER
        return error as? BluetoothKeyError == .locationDenied
        #else
        return false
        #endif
    }
}

#if WITH_BLE_PROVIDER
extension SmartYardBLE: BluetoothDevice {}
#endif
