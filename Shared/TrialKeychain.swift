import Foundation
import Security

enum TrialKeychain {
    static func existingFirstOpen() -> Date? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Launch.appGroup,
            kSecAttrAccount as String: "trial-start"
        ]
        var read = query
        read[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(read as CFDictionary, &value) == errSecSuccess,
              let data = value as? Data else { return nil }
        return try? JSONDecoder().decode(Date.self, from: data)
    }
}
