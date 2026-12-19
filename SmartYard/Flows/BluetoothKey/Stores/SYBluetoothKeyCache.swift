import Foundation
import Security

/// The session identifier changes on logout, operator change or loss of BLE access.
struct SYBluetoothKeyCache {
    private let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "SmartYard.BluetoothKey",
        kSecAttrAccount as String: "current"
    ]

    private struct Entry: Codable {
        let session: String
        let key: String
    }

    func read(session: String) -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              entry.session == session else { return nil }
        return entry.key
    }

    func save(_ key: String, session: String) {
        guard let data = try? JSONEncoder().encode(Entry(session: session, key: key)) else { return }
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let result = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if result == errSecItemNotFound {
            SecItemAdd(query.merging(values) { _, value in value } as CFDictionary, nil)
        } else if result != errSecSuccess {
            clear()
        }
    }

    func clear() {
        SecItemDelete(query as CFDictionary)
    }
}
