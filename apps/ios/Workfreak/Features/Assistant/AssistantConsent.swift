import SwiftUI

/// Izričit pristanak da podaci, i oni o zdravlju, idu firmi Anthropic. Bez njega `AssistantClient` ne šalje ništa,
/// ni kad je asistent povezan. Čuva se samo na telefonu.
enum AssistantConsent {
    /// Povećaj kad se promeni šta se šalje ili kome: stari pristanak tada više ne važi i traži se nov.
    private static let version = 1
    private static let versionKey = "assistant.consent.version"
    private static let dateKey = "assistant.consent.date"

    private static var defaults: UserDefaults { .standard }

    static var given: Bool { defaults.integer(forKey: versionKey) == version }

    /// Kada je važeći pristanak dat.
    static var date: Date? { given ? defaults.object(forKey: dateKey) as? Date : nil }

    static func give() {
        defaults.set(version, forKey: versionKey)
        defaults.set(Date.now, forKey: dateKey)
        KeychainStore.noteChange()
    }

    static func withdraw() {
        defaults.removeObject(forKey: versionKey)
        defaults.removeObject(forKey: dateKey)
        AssistantClient.cancelAll()
        KeychainStore.noteChange()
    }
}

/// Politika privatnosti i uslovi na sajtu, na jeziku aplikacije.
enum LegalLink {
    static var privacy: URL { page("privacy") }
    static var terms: URL { page("terms") }

    private static func page(_ name: String) -> URL {
        URL(string: "https://www.workfreak.me/\(AppLanguage.shared.current.rawValue)/\(name)")!
    }
}

/// Prekidač za pristanak: šta ide, kome i kako se povlači. Uvek počinje isključen.
struct AssistantConsentCard: View {
    @Binding var given: Bool

    var body: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $given) {
                    Text(L("Pristajem na slanje podataka"))
                        .font(.system(size: 16, weight: .heavy))
                }
                .tint(Theme.accent)
                Group {
                    Text(L("Da bi asistent odgovarao, firmi Anthropic idu tvoje poruke i slike obroka, obroci, treninzi, navike, beleške, ciljevi i sati kad si u obavezama. Idu i podaci o zdravlju: težina, san, koraci, potrošnja i puls."))
                    Text(L("Sa pozivnim kodom poruke prolaze kroz naš server, koji ih ne čuva. Sa svojim ključem idu pravo sa telefona."))
                    if let date = AssistantConsent.date {
                        Text(L("Pristanak dat: \(date.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.shared.current.locale)))"))
                    } else {
                        Text(L("Pristanak možeš da povučeš kad god hoćeš. Tada slanje odmah prestaje."))
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                Text(L("Asistent je veštačka inteligencija, a ne lekar ili nutricionista. Može da pogreši."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 20) {
                    Link(L("Politika privatnosti"), destination: LegalLink.privacy)
                    Link(L("Uslovi korišćenja"), destination: LegalLink.terms)
                }
                .font(.system(size: 14, weight: .bold))
                .frame(minHeight: 44)
            }
        }
        .onChange(of: given) { _, isOn in
            guard isOn != AssistantConsent.given else { return }
            if isOn { AssistantConsent.give() } else { AssistantConsent.withdraw() }
        }
    }
}
