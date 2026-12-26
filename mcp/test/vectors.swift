// Proverava da CryptoKit na telefonu računa isto što i Node na računaru.
// Pokretanje na Macu, iz foldera mcp: swift test/vectors.swift
import CryptoKit
import Foundation

let file = try Data(contentsOf: URL(fileURLWithPath: "test/vectors.json"))
let vectors = try JSONSerialization.jsonObject(with: file) as! [String: Any]

func base64url(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

func fromBase64url(_ text: String) -> Data {
    var clean = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while clean.count % 4 != 0 { clean += "=" }
    return Data(base64Encoded: clean)!
}

func check(_ name: String, _ passed: Bool) {
    print(passed ? "ok   \(name)" : "PAD  \(name)")
    if !passed { exit(1) }
}

let prefix = "workfreak-mailbox/1"
let secret = SymmetricKey(data: fromBase64url(vectors["secret"] as! String))

func derive(_ name: String, _ length: Int) -> SymmetricKey {
    HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, info: Data("\(prefix)/\(name)".utf8), outputByteCount: length)
}

func text(_ key: SymmetricKey) -> String { base64url(key.withUnsafeBytes { Data($0) }) }

let id = text(derive("id", 16))
check("id", id == vectors["id"] as? String)
check("token", text(derive("token", 32)) == vectors["token"] as? String)

func checkSealed(_ name: String, key: SymmetricKey, expectedKey: String, label: String) throws {
    check("\(name): ključ", text(key) == vectors[expectedKey] as? String)
    let entry = vectors[name] as! [String: Any]
    let sealed = Data(base64Encoded: entry["sealed"] as! String)!
    check("\(name): verzija", sealed.first == 1)
    let box = try AES.GCM.SealedBox(combined: sealed.dropFirst())
    let plain = try AES.GCM.open(box, using: key, authenticating: Data(label.utf8))
    check("\(name): dužina", plain.count % 4096 == 0)
    let value = try JSONSerialization.jsonObject(with: plain) as! NSDictionary
    check("\(name): sadržaj", value == entry["value"] as! NSDictionary)
    // Isti ulaz i ista jednokratna vrednost moraju dati isti zapis do poslednjeg bajta.
    let again = try AES.GCM.seal(plain, using: key, nonce: box.nonce, authenticating: Data(label.utf8))
    check("\(name): zaključavanje", Data([1]) + again.combined! == sealed)
}

try checkSealed("snapshot", key: derive("snapshot-key", 32), expectedKey: "snapshot_key", label: "\(prefix)/snapshot/\(id)")
let changeId = (vectors["change"] as! [String: Any])["id"] as! String
try checkSealed("change", key: derive("change-key", 32), expectedKey: "change_key", label: "\(prefix)/change/\(id)/\(changeId)")
print("Swift i Node se slažu.")
