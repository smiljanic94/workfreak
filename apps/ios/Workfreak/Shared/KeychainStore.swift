import Foundation
import Security

/// Tajne za asistenta: sopstveni API ključ ili token člana sa porodičnog servera.
/// Stoje u Keychainu ovog telefona i ne idu u iCloud.
enum KeychainStore {
    private static let service = "me.workfreak.app"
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

    /// Ključ stoji pod imenom svoje firme, pa ne može da ode drugoj.
    private static func keyAccount(_ company: AssistantCompany) -> String { company.rawValue + "-api-key" }

    /// Na telefonu je najviše jedan sopstveni ključ.
    static var ownKey: (company: AssistantCompany, key: String)? {
        for company in AssistantCompany.allCases {
            if let key = read(keyAccount(company)) { return (company, key) }
        }
        return nil
    }

    static var hasKey: Bool { ownKey != nil }

    /// Nov ključ zamenjuje stari, i kad je od druge firme.
    @discardableResult
    static func saveKey(_ key: String, for company: AssistantCompany) -> Bool {
        defer { noteChange() }
        guard save(key, account: keyAccount(company)) else { return false }
        for other in AssistantCompany.allCases where other != company { delete(keyAccount(other)) }
        return true
    }

    static func deleteKey() {
        AssistantCompany.allCases.forEach { delete(keyAccount($0)) }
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

    /// Asistent ima put do modela: preko porodičnog servera ili sopstvenim ključem.
    static var isConnected: Bool { hasToken || hasKey }

    /// Brojač promena veze i pristanka. Ekrani ga čitaju, pa se predlog na početnoj napravi iznova čim se asistent poveže ili odveže.
    static let changeKey = "assistant.linkVersion"

    static func noteChange() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: changeKey) + 1, forKey: changeKey)
    }
}
