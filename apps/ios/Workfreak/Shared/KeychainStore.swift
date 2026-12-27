import Foundation
import Security

/// Tajne za Claude: sopstveni API ključ ili token člana sa porodičnog servera.
/// Stoje u Keychainu ovog telefona i ne idu u iCloud.
enum KeychainStore {
    private static let service = "me.workfreak.app"
    private static let keyAccount = "anthropic-api-key"
    private static let tokenAccount = "family-server-token"

    private static func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func read(_ account: String) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty
        else { return nil }
        return value
    }

    @discardableResult
    private static func save(_ value: String, account: String) -> Bool {
        delete(account)
        var attributes = baseQuery(account)
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    private static func delete(_ account: String) {
        SecItemDelete(baseQuery(account) as CFDictionary)
    }

    // MARK: Sopstveni API ključ

    static func readKey() -> String? { read(keyAccount) }

    static var hasKey: Bool { readKey() != nil }

    @discardableResult
    static func saveKey(_ key: String) -> Bool {
        defer { noteChange() }
        return save(key, account: keyAccount)
    }

    static func deleteKey() {
        delete(keyAccount)
        noteChange()
    }

    // MARK: Token člana sa porodičnog servera

    static func readToken() -> String? { read(tokenAccount) }

    static var hasToken: Bool { readToken() != nil }

    @discardableResult
    static func saveToken(_ token: String) -> Bool {
        defer { noteChange() }
        return save(token, account: tokenAccount)
    }

    static func deleteToken() {
        delete(tokenAccount)
        noteChange()
    }

    // MARK: Povezani računari

    /// Tajna iz koje se izvode ključevi jednog računara (docs/mailbox.md).
    static func readMailbox(_ id: String) -> Data? { read("mailbox-" + id).flatMap { Data(base64Encoded: $0) } }

    static func saveMailbox(_ secret: Data, id: String) -> Bool { save(secret.base64EncodedString(), account: "mailbox-" + id) }

    static func deleteMailbox(_ id: String) { delete("mailbox-" + id) }

    /// Asistent ima put do Claudea: preko porodičnog servera ili sopstvenim ključem.
    static var isConnected: Bool { hasToken || hasKey }

    /// Brojač promena veze i pristanka. Ekrani ga čitaju, pa se predlog na početnoj napravi iznova čim se asistent poveže ili odveže.
    static let changeKey = "assistant.linkVersion"

    static func noteChange() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: changeKey) + 1, forKey: changeKey)
    }
}
