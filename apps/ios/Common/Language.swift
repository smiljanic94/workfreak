import Foundation
import Observation

/// Jezici aplikacije. Srpski je izvorni: tekst u kodu je na srpskom, a ostali jezici su prevodi u `lang-*.json`.
/// Nov jezik: nov slučaj ovde i nov fajl prevoda pored postojećih.
enum AppLang: String, CaseIterable, Identifiable {
    case sr, en, de, es, fr

    var id: String { rawValue }

    /// Ime jezika na tom jeziku, za birač.
    var nativeName: String {
        switch self {
        case .sr: return "Srpski"
        case .en: return "English"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .fr: return "Français"
        }
    }

    /// Zapis brojeva, datuma i dana u nedelji.
    var locale: Locale {
        switch self {
        case .sr: return Locale(identifier: "sr_Latn_RS")
        case .en: return Locale(identifier: "en_GB")
        case .de: return Locale(identifier: "de_DE")
        case .es: return Locale(identifier: "es_ES")
        case .fr: return Locale(identifier: "fr_FR")
        }
    }

    /// Jezici za prepoznavanje govora, od najboljeg ka rezervnom.
    var speechLocales: [String] {
        switch self {
        case .sr: return ["sr-RS", "sr-Latn-RS", "hr-HR", "bs-BA"]
        case .en: return ["en-US", "en-GB"]
        case .de: return ["de-DE"]
        case .es: return ["es-ES", "es-MX"]
        case .fr: return ["fr-FR"]
        }
    }

    /// Kako se jezik zove u uputstvu asistentu. Uputstva su uvek na srpskom, a ovo kaže na kom jeziku on piše.
    var promptName: String {
        switch self {
        case .sr: return "srpskom, latinicom"
        case .en: return "engleskom"
        case .de: return "nemačkom"
        case .es: return "španskom"
        case .fr: return "francuskom"
        }
    }

    /// Rečenica za uputstvo asistentu: na kom jeziku piše sve što korisnik vidi.
    var promptRule: String {
        if self == .sr {
            return "Piši na srpskom, latinicom, na ti."
        }
        return "Korisnik čita na \(promptName) jeziku. Sve što on vidi piši na tom jeziku, neformalno, kao kad se nekome obraćaš sa „ti“: "
            + "odgovor, nazive obroka i stavki, beleške i predloge. Podaci i uputstva su na srpskom; ono što iz njih prenosiš korisniku prevedi."
    }
}

/// Jezik na kom aplikacija radi: onaj koji korisnik izabere, a dok ne izabere, jezik telefona.
/// Ako jezik telefona nije podržan, važi engleski. Izbor se čuva tek kad ga korisnik napravi.
@Observable
final class AppLanguage {
    static let shared = AppLanguage()

    private static let storageKey = "app.language"

    /// Jezik koji je korisnik izabrao; `nil` znači da se prati jezik telefona.
    var chosen: AppLang? {
        didSet {
            if let chosen {
                UserDefaults.standard.set(chosen.rawValue, forKey: Self.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.storageKey)
            }
        }
    }

    init() {
        chosen = UserDefaults.standard.string(forKey: Self.storageKey).flatMap { AppLang(rawValue: $0) }
    }

    var current: AppLang {
        chosen ?? Self.phone
    }

    /// Jezici na kojima se srpski razume bez prevoda.
    private static let nearSerbian: Set<String> = ["hr", "bs", "sh", "cnr"]

    /// Prvi jezik sa spiska jezika telefona koji aplikacija zna, inače engleski.
    static let phone: AppLang = {
        for identifier in Locale.preferredLanguages {
            guard let code = Locale(identifier: identifier).language.languageCode?.identifier else { continue }
            if let lang = AppLang(rawValue: code) { return lang }
            if nearSerbian.contains(code) { return .sr }
        }
        return .en
    }()
}

/// Prevodi: za svaki jezik tabela „srpski tekst → prevod“, učitana iz fajla pri prvoj upotrebi.
enum Translations {
    private static var tables: [AppLang: [String: String]] = [:]
    private static let lock = NSLock()

    static func table(_ lang: AppLang) -> [String: String] {
        lock.lock()
        defer { lock.unlock() }
        if let ready = tables[lang] {
            return ready
        }
        var loaded: [String: String] = [:]
        if let url = Bundle.main.url(forResource: "lang-\(lang.rawValue)", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            loaded = parsed
        }
        tables[lang] = loaded
        return loaded
    }

    /// Prevod srpskog teksta na jezik aplikacije. Bez prevoda ostaje srpski tekst.
    static func find(_ key: String) -> String {
        let lang = AppLanguage.shared.current
        if lang == .sr {
            return key
        }
        return table(lang)[key] ?? key
    }
}

/// Tekst iz koda sa umetnutim vrednostima. Vrednosti postaju {1}, {2}… pa prevod može da im promeni redosled:
/// „Ostaje \(x) kcal“ se traži kao „Ostaje {1} kcal“.
struct LocalText: ExpressibleByStringInterpolation {
    struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var values: [String] = []

        init(literalCapacity: Int, interpolationCount: Int) {}

        mutating func appendLiteral(_ literal: String) {
            key += literal
        }

        mutating func appendInterpolation<Value>(_ value: Value) {
            values.append(String(describing: value))
            key += "{\(values.count)}"
        }
    }

    let key: String
    let values: [String]

    init(stringLiteral value: String) {
        key = value
        values = []
    }

    init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        values = stringInterpolation.values
    }
}

/// Tekst na jeziku aplikacije. Piše se na srpskom, na mestu gde se prikazuje: `L("Ostaje \(x) kcal")`.
/// Pošto čita izabrani jezik, prikaz koji ga pozove sam se osveži kad se jezik promeni.
func L(_ text: LocalText) -> String {
    var result = Translations.find(text.key)
    for (index, value) in text.values.enumerated() {
        result = result.replacingOccurrences(of: "{\(index + 1)}", with: value)
    }
    return result
}

/// Isto, za tekst koji nije napisan na licu mesta nego stiže iz podataka (naziv vežbe, oprema).
func L(key: String) -> String {
    Translations.find(key)
}
