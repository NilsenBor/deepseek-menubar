import Foundation
import Security

/// The single API key is stored in the macOS Keychain.
enum KeychainStore {
    private static let service = "com.deepseekbalance.menubar"
    private static let keyAccount = "deepseek-api-key"
    private static let legacyEntriesAccount = "api-keys"

    private struct LegacyKeyEntry: Decodable {
        let apiKey: String
    }

    static func loadKey() -> String? {
        if let data = read(account: keyAccount),
           let key = String(data: data, encoding: .utf8),
           !key.isEmpty {
            return key
        }

        // Migrate the multi-key array used by older versions; keep the first key.
        if let data = read(account: legacyEntriesAccount),
           let entries = try? JSONDecoder().decode([LegacyKeyEntry].self, from: data),
           let key = entries.first?.apiKey,
           !key.isEmpty {
            try? saveKey(key)
            return key
        }

        return nil
    }

    static func saveKey(_ key: String) throws {
        try write(Data(key.utf8), account: keyAccount)
        delete(account: legacyEntriesAccount)
    }

    static func deleteKey() {
        delete(account: keyAccount)
        delete(account: legacyEntriesAccount)
    }

    private static func read(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }

    private static func write(_ data: Data, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )

        if updateStatus == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError(status: addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError(status: updateStatus)
        }
    }

    private static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

struct KeychainError: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
        return message
    }
}
