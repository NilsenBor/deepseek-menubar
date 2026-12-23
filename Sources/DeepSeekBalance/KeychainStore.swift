import Foundation
import Security

/// API keys are stored only in the macOS Keychain and never written to project files.
enum KeychainStore {
    private static let service = "com.deepseekbalance.menubar"
    private static let legacyAccount = "deepseek-api-key"
    private static let entriesAccount = "api-keys"

    static func loadEntries() -> [APIKeyEntry] {
        if let data = read(account: entriesAccount),
           let entries = try? JSONDecoder().decode([APIKeyEntry].self, from: data) {
            return entries
        }

        // Migrate the single-key format used by earlier versions.
        if let data = read(account: legacyAccount),
           let legacy = String(data: data, encoding: .utf8),
           !legacy.isEmpty {
            let entry = APIKeyEntry(id: UUID(), label: "Key 1", apiKey: legacy)
            try? saveEntries([entry])
            return [entry]
        }

        return []
    }

    static func saveEntries(_ entries: [APIKeyEntry]) throws {
        let data = try JSONEncoder().encode(entries)
        try write(data, account: entriesAccount)
        delete(account: legacyAccount)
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
