import SwiftUI

/// Izričit pristanak da podaci, i oni o zdravlju, idu firmi čiji model odgovara. Bez njega `AssistantClient` ne šalje ništa,
/// ni kad je asistent povezan. Daje se za svaku firmu posebno i čuva se samo na telefonu.
enum AssistantConsent {
    /// Povećaj kad se promeni šta se šalje: stari pristanak tada više ne važi i traži se nov.
    private static let version = 4

    private static var defaults: UserDefaults { .standard }

    /// Anthropic je bio prva firma, pa njen zapis nema ime.
    private static func key(_ part: String, _ company: AssistantCompany) -> String {
        "assistant.consent." + part + (company == .anthropic ? "" : "." + company.rawValue)
    }

    /// Firma kojoj bi sada otišla poruka. Token člana ima prednost, kao u `AssistantClient`.
    static var company: AssistantCompany {
        KeychainStore.hasToken ? .anthropic : KeychainStore.ownKey?.company ?? .anthropic
    }

    /// Pristanak za firmu sa kojom je asistent sada povezan.
    static var given: Bool { given(for: company) }

    static func given(for company: AssistantCompany) -> Bool { defaults.integer(forKey: key("version", company)) == version }

    /// Kada je važeći pristanak dat.
    static func date(for company: AssistantCompany) -> Date? {
        given(for: company) ? defaults.object(forKey: key("date", company)) as? Date : nil
    }

    static func give(for company: AssistantCompany) {
        defaults.set(version, forKey: key("version", company))
        defaults.set(Date.now, forKey: key("date", company))
        KeychainStore.noteChange()
    }

    static func withdraw(for companies: [AssistantCompany] = AssistantCompany.allCases) {
        for company in companies {
            defaults.removeObject(forKey: key("version", company))
            defaults.removeObject(forKey: key("date", company))
        }
        AssistantClient.cancelAll()
        KeychainStore.noteChange()
    }
}

/// Politika privatnosti i uslovi na sajtu, na jeziku aplikacije, i adresa podrške.
enum LegalLink {
    static let email = "support@workfreak.me"
    static let support = URL(string: "mailto:" + email)!
    static var privacy: URL { page("privacy") }
    static var terms: URL { page("terms") }

    private static func page(_ name: String) -> URL {
        URL(string: "https://www.workfreak.me/\(AppLanguage.shared.current.rawValue)/\(name)")!
    }
}

/// Prekidač za pristanak: šta ide, kome i kako se povlači. Uvek počinje isključen.
struct AssistantConsentCard: View {
    let company: AssistantCompany
    let given: Bool

    var body: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: Binding(get: { given }, set: { isOn in
                    if isOn { AssistantConsent.give(for: company) } else { AssistantConsent.withdraw(for: [company]) }
                })) {
                    Text(L("Pristajem na slanje podataka"))
                        .font(.app(.strong))
                }
                .tint(Theme.accent)
                Group {
                    Text(L("Da bi asistent odgovarao, firmi \(company.name) idu tvoje poruke i slike obroka, obroci, treninzi, navike, beleške, ciljevi, vreme ustajanja i treninga i sati kad si u obavezama. Idu i podaci o zdravlju: težina, san, koraci, potrošnja, puls i varijabilnost pulsa. Uz današnje brojeve ide i pregled poslednje četiri nedelje."))
                    Text(L("Sa pozivnim kodom poruke prolaze kroz naš server, koji ih ne čuva. Sa svojim ključem idu pravo sa telefona."))
                    if let date = AssistantConsent.date(for: company) {
                        Text(L("Pristanak dat: \(date.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.shared.current.locale)))"))
                    } else {
                        Text(L("Pristanak možeš da povučeš kad god hoćeš. Tada slanje odmah prestaje."))
                    }
                }
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                Text(L("Asistent je veštačka inteligencija, a ne lekar ili nutricionista. Može da pogreši."))
                    .font(.app(.note))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    Link(L("Politika privatnosti"), destination: LegalLink.privacy)
                    Link(L("Uslovi korišćenja"), destination: LegalLink.terms)
                }
                .font(.app(.action))
                .frame(minHeight: 44)
                Link(L("Politika privatnosti firme \(company.name)"), destination: company.privacyPolicy)
                    .font(.app(.action))
                    .frame(minHeight: 44)
            }
        }
    }
}
