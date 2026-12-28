import Foundation

/// PRIVREMENO, dok traje proba: probne (Debug) verzije iz Xcode-a same povežu asistenta
/// Anthropic API ključem iz `DEV_ANTHROPIC_KEY` u `Local.xcconfig`, da se posle svake nove
/// instalacije ne unosi pozivni kod ili ključ. Release verzija ne dobija ni ključ ni ovaj kod.
///
/// Kad proba prođe, obrisati: ovaj fajl, poziv u `WorkfreakApp`, `WorkfreakDevKey` u `Info.plist`
/// i `DEV_ANTHROPIC_KEY` / `DEV_KEY_IN_BUILD` u `Config.xcconfig` i `Local.xcconfig`.
enum DevAccess {
    static func connect() {
        #if DEBUG
        let key = (Bundle.main.object(forInfoDictionaryKey: "WorkfreakDevKey") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Upisuje se samo kad se razlikuje od sačuvanog, da se veza ne menja pri svakom pokretanju. Ključ druge firme ostaje.
        let own = KeychainStore.ownKey
        guard !key.isEmpty, own == nil || (own?.company == .anthropic && own?.key != key) else { return }
        KeychainStore.saveKey(key, for: .anthropic)
        #endif
    }
}
