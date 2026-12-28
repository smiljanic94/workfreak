import Foundation
import SwiftUI

/// Porodični server: čuva API ključ, pušta članove po pozivnom kodu i broji potrošnju.
/// Aplikacija od njega dobija token i preko njega šalje poruke Claudeu. Server ne čuva sadržaj poruka.
enum FamilyServer {
    /// Adresa servera iz `SERVER_HOST` (Config.xcconfig ili Local.xcconfig). Kad je prazna, adresa se kuca u Nalogu.
    static let builtInURL = Bundle.main.object(forInfoDictionaryKey: "WorkfreakServerHost") as? String ?? ""

    private static let urlKey = "server.url"
    private static let memberKey = "server.member"

    static var hasBuiltInURL: Bool { !builtInURL.isEmpty }

    /// Ugrađena adresa, ili ona upisana u Nalogu dok ugrađene nema. Dozvoljen je samo https.
    static var baseURL: URL? {
        let text = hasBuiltInURL ? builtInURL : (UserDefaults.standard.string(forKey: urlKey) ?? "")
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix("/") { clean.removeLast() }
        guard !clean.isEmpty else { return nil }
        if !clean.contains("://") { clean = "https://" + clean }
        guard let url = URL(string: clean), url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    static var memberName: String? {
        UserDefaults.standard.string(forKey: memberKey)
    }

    /// Raste pri brisanju svih podataka, da povezivanje koje je tada u toku ne ostavi nov nalog.
    static var round = 0

    /// Zamenjuje pozivni kod tokenom. Kod važi jednom.
    static func redeem(code: String) async throws -> String {
        guard let base = baseURL else {
            throw AssistantError.proxy(L("Adresa servera nije podešena."))
        }
        let started = round
        var request = URLRequest(url: base.appendingPathComponent("v1/redeem"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["code": code])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AssistantError.proxy(L("Server nije dostupan. Proveri mrežu, pa pokušaj ponovo."))
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let token = json?["token"] as? String, !token.isEmpty else {
            let message = (json?["error"] as? [String: Any])?["message"] as? String
            throw AssistantError.proxy(problem(status: status, serverText: message, redeeming: true))
        }
        guard round == started else {
            try? await deleteAccount(token: token)
            throw CancellationError()
        }
        guard KeychainStore.saveToken(token) else {
            throw AssistantError.proxy(L("Token nije mogao da se sačuva na telefonu."))
        }
        let name = json?["name"] as? String ?? ""
        UserDefaults.standard.set(name, forKey: memberKey)
        return name
    }

    /// Server piše samo na srpskom. Na ostalim jezicima poruka se bira po vrsti greške.
    static func problem(status: Int, serverText: String?, redeeming: Bool) -> String {
        if AppLanguage.shared.current == .sr, let serverText {
            return serverText
        }
        switch status {
        case 400 where redeeming: return L("Kod ima osam znakova.")
        case 404 where redeeming: return L("Kod ne važi ili je već iskorišćen.")
        case 401: return L("Pristup nije odobren. Unesi pozivni kod ponovo.")
        case 403: return L("Pristup je isključen. Javi se onome ko ti je dao kod.")
        case 413: return L("Zahtev je prevelik.")
        case 429: return L("Previše zahteva za sada. Pokušaj ponovo kasnije.")
        case 502: return L("Claude trenutno nije dostupan. Pokušaj ponovo.")
        default: return redeeming ? L("Server je odbio kod (\(status)).") : L("Server je vratio grešku (\(status)).")
        }
    }

    /// Briše nalog na serveru: ime, token, pozivnicu i potrošnju. Ako server više ne zna token (401), nalog je već obrisan.
    static func deleteAccount() async throws {
        guard let token = KeychainStore.readToken() else { return }
        try await deleteAccount(token: token)
    }

    private static func deleteAccount(token: String) async throws {
        guard let base = baseURL else {
            throw AssistantError.proxy(L("Adresa servera nije podešena."))
        }
        var request = URLRequest(url: base.appendingPathComponent("v1/member"))
        request.httpMethod = "DELETE"
        request.timeoutInterval = 30
        request.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        guard let (_, response) = try? await URLSession.shared.data(for: request) else {
            throw AssistantError.proxy(L("Server nije dostupan. Proveri mrežu, pa pokušaj ponovo."))
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 || status == 401 else {
            throw AssistantError.proxy(L("Server je vratio grešku (\(status))."))
        }
    }

    static func disconnect() {
        KeychainStore.deleteToken()
        UserDefaults.standard.removeObject(forKey: memberKey)
    }
}

/// Kako je asistent trenutno povezan.
enum AssistantLink: Equatable {
    case family(String)
    case ownKey(AssistantCompany)
    case none

    static var current: AssistantLink {
        if KeychainStore.hasToken { return .family(FamilyServer.memberName ?? "") }
        if let own = KeychainStore.ownKey { return .ownKey(own.company) }
        return .none
    }

    var isConnected: Bool { self != .none }

    /// Asistent sme da radi: povezan je i korisnik je pristao na slanje podataka.
    static var isReady: Bool { KeychainStore.isConnected && AssistantConsent.given }

    private var waitsForConsent: Bool { isConnected && !AssistantConsent.given }

    var symbol: String {
        if waitsForConsent { return "hand.raised.fill" }
        return isConnected ? "checkmark" : "sparkles"
    }

    /// `idle` je boja dok veze nema.
    func tint(idle: Color) -> Color {
        if waitsForConsent { return Theme.butter }
        return isConnected ? Theme.sage : idle
    }

    var title: String {
        if waitsForConsent { return L("Čeka tvoj pristanak") }
        switch self {
        case .family: return L("Povezan")
        case .ownKey: return L("Svoj ključ")
        case .none: return L("Nije povezan")
        }
    }

    var detail: String {
        switch self {
        case .family(let name): return name.isEmpty ? L("Porodični server") : L("Porodični server · \(name)")
        case .ownKey(let company): return L("Pravo ka firmi \(company.name)")
        case .none: return L("Pozivni kod ili svoj ključ")
        }
    }

    /// Jedan red za spisak u Nalogu.
    var summary: String {
        if waitsForConsent { return L("Čeka tvoj pristanak") }
        switch self {
        case .family(let name): return name.isEmpty ? L("Povezan") : L("Povezan · \(name)")
        case .ownKey: return L("Svoj ključ")
        case .none: return L("Nije povezan")
        }
    }
}

/// Veza asistenta: stanje gore, pa jedan unos odjednom (pozivni kod ili svoj ključ).
/// Isti deo se koristi u Nalogu i pri prvom pokretanju.
struct AssistantConnectionPanel: View {
    private enum Mode {
        case code, key
    }

    @State private var link = AssistantLink.current
    @State private var hasKey = KeychainStore.hasKey
    /// Ko već ima svoj ključ zatiče svoju firmu, pa tu i povlači pristanak.
    @State private var mode: Mode = KeychainStore.hasKey ? .key : .code
    @State private var picked = KeychainStore.ownKey?.company ?? .anthropic
    @State private var code = ""
    @State private var newKey = ""
    @State private var isBusy = false
    @State private var problem: String?
    @State private var showInfo = false
    @State private var scanning = false
    /// Brisanje ključa i prekid veze se potvrđuju: ključ se posle ne može vratiti.
    @State private var confirmKeyRemoval = false
    @State private var confirmDisconnect = false
    /// Zašto nalog na serveru nije obrisan pri prekidu veze.
    @State private var serverProblem: String?
    @AppStorage(KeychainStore.changeKey) private var linkVersion = 0
    @AppStorage("server.url") private var serverURL = ""

    private var cleanKey: String {
        newKey.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Firma o kojoj ekran sada govori: kod uvek vodi na Anthropic, a svoj ključ na izabranu.
    private var company: AssistantCompany {
        if case .family = link { return .anthropic }
        return mode == .code ? .anthropic : picked
    }

    private var consent: Bool {
        // Brojač se menja sa svakim pristankom, pa se ekran osveži.
        _ = linkVersion
        return AssistantConsent.given(for: company)
    }

    private var codeReady: Bool {
        code.replacingOccurrences(of: "-", with: "").count == 8
    }

    var body: some View {
        VStack(spacing: 12) {
            status
            AssistantConsentCard(company: company, given: consent)
            if case .family = link {
                EmptyView()
            } else {
                entry
            }
        }
        .animation(.snappy(duration: 0.25), value: link)
        .animation(.snappy(duration: 0.25), value: mode)
        .animation(.snappy(duration: 0.25), value: consent)
        // Ishod povezivanja i prekida mora da se vidi, pa se ekran dotle ne napušta.
        .navigationBarBackButtonHidden(isBusy)
        .interactiveDismissDisabled(isBusy)
        .sheet(isPresented: $scanning) { KeyScanner(onKey: scanned) }
    }

    // MARK: Stanje

    private var status: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: link.symbol)
                        .font(.system(size: 20, weight: .bold))
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(link.tint(idle: Theme.ground)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(link.title)
                            .font(.system(size: 18, weight: .heavy))
                        Text(link.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Button {
                        showInfo.toggle()
                    } label: {
                        Image(systemName: "info")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(showInfo ? Theme.ground : Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(showInfo ? Theme.ink : Theme.ground))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Šta ide asistentu"))
                }
                .accessibilityElement(children: .contain)

                if showInfo {
                    Text(L("Asistentu idu poruke, beleške, navike, slika tanjira bez lokacije i brojevi dana. Ne idu ime, mejl ni nazivi sastanaka. Ključ i token stoje u Keychainu ovog telefona. Model: \(company.provider.model)."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }

                if case .family = link {
                    removeButton(L("Prekini vezu")) { confirmDisconnect = true }
                        .disabled(isBusy)
                } else if hasKey {
                    removeButton(L("Obriši ključ")) { confirmKeyRemoval = true }
                }
            }
            .animation(.snappy(duration: 0.25), value: showInfo)
        }
        .confirmationDialog(L("Obrisati API ključ sa ovog telefona?"), isPresented: $confirmKeyRemoval, titleVisibility: .visible) {
            Button(L("Obriši ključ"), role: .destructive) {
                KeychainStore.deleteKey()
                refresh()
            }
            Button(L("Otkaži"), role: .cancel) {}
        } message: {
            Text(L("Ključ se ne može vratiti; moraćeš ponovo da ga nalepiš."))
        }
        .confirmationDialog(L("Prekinuti vezu sa porodičnim serverom?"), isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button(L("Prekini vezu"), role: .destructive) {
                disconnect()
            }
            Button(L("Otkaži"), role: .cancel) {}
        } message: {
            Text(L("Tvoj nalog na serveru se briše. Za ponovno povezivanje treba nov pozivni kod."))
        }
        .serverProblemAlert($serverProblem, phoneOnly: L("Prekini samo na telefonu"), retry: disconnect) {
            FamilyServer.disconnect()
            refresh()
        }
    }

    private func removeButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.red)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.ground))
        }
        .buttonStyle(.plain)
    }

    // MARK: Unos

    private var entry: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    segment(L("Pozivni kod"), symbol: "person.2.fill", value: .code)
                    segment(L("Svoj ključ"), symbol: "key.fill", value: .key)
                }
                .padding(4)
                .background(Capsule().fill(Theme.ground))

                if mode == .code {
                    if !FamilyServer.hasBuiltInURL {
                        field {
                            TextField(L("Adresa servera"), text: $serverURL)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 15))
                        }
                    }
                    field {
                        TextField("ABCD-EFGH", text: $code)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.system(size: 22, weight: .heavy, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .accessibilityLabel(L("Pozivni kod"))
                            .onChange(of: code) { _, typed in
                                let formatted = Self.format(typed)
                                if formatted != typed { code = formatted }
                                problem = nil
                            }
                    }
                    action(L("Poveži"), enabled: codeReady && consent) { connect() }
                } else {
                    HStack(spacing: 6) {
                        ForEach(AssistantCompany.allCases, id: \.self) { choice in
                            pill(choice.title, isOn: picked == choice) { picked = choice }
                        }
                    }
                    .padding(4)
                    .background(Capsule().fill(Theme.ground))
                    field {
                        SecureField(hasKey ? L("Nalepi novi ključ") : L("Nalepi API ključ"), text: $newKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 15))
                    }
                    action(L("Sačuvaj"), enabled: !cleanKey.isEmpty && consent) { save(cleanKey, for: picked) }
                    Button {
                        problem = nil
                        scanning = true
                    } label: {
                        Label(L("Skeniraj sa računara"), systemImage: "qrcode.viewfinder")
                            .font(.system(size: 15, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(Theme.ground))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!consent)
                    .opacity(consent ? 1 : 0.35)
                }

                if !consent {
                    Text(L("Za povezivanje prvo uključi pristanak."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func segment(_ title: String, symbol: String, value: Mode) -> some View {
        pill(title, symbol: symbol, isOn: mode == value) { mode = value }
    }

    private func pill(_ title: String, symbol: String? = nil, isOn: Bool, choose: @escaping () -> Void) -> some View {
        Button {
            choose()
            problem = nil
        } label: {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(isOn ? Theme.ground : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Capsule().fill(isOn ? Theme.ink : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func field<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.ground))
    }

    private func action(_ title: String, enabled: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            ZStack {
                Text(title)
                    .opacity(isBusy ? 0 : 1)
                if isBusy {
                    ProgressView()
                        .tint(Theme.ground)
                }
            }
            .font(.system(size: 16, weight: .heavy))
            .foregroundStyle(Theme.ground)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Capsule().fill(Theme.ink))
        }
        .buttonStyle(.plain)
        .disabled(!enabled || isBusy)
        .opacity(enabled ? 1 : 0.35)
    }

    /// Kod se piše velikim slovima, sa crticom posle četvrtog znaka, najviše osam znakova.
    static func format(_ text: String) -> String {
        let clean = text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8)
        guard clean.count > 4 else { return String(clean) }
        return String(clean.prefix(4)) + "-" + String(clean.dropFirst(4))
    }

    /// Kod kaže čiji je ključ. Za drugu firmu prvo treba njen pristanak.
    private func scanned(_ code: KeyCode) {
        picked = code.company
        guard AssistantConsent.given(for: code.company) else {
            problem = L("Ovo je ključ za \(code.company.name). Uključi pristanak za tu firmu, pa skeniraj ponovo.")
            return
        }
        save(code.key, for: code.company)
    }

    /// Upisan ili skeniran ključ ide istim putem.
    private func save(_ key: String, for company: AssistantCompany) {
        guard company.accepts(key) else {
            problem = L("Ovo nije običan API ključ firme \(company.name).")
            return
        }
        guard KeychainStore.saveKey(key, for: company) else {
            problem = L("Ključ nije mogao da se sačuva.")
            return
        }
        Haptics.success()
        newKey = ""
        refresh()
    }

    private func refresh() {
        link = AssistantLink.current
        hasKey = KeychainStore.hasKey
        // Pristanak ostaje samo za firmu sa kojom je asistent povezan; za novu vezu se daje ponovo.
        AssistantConsent.withdraw(for: AssistantCompany.allCases.filter { !link.isConnected || $0 != AssistantConsent.company })
    }

    private func disconnect() {
        isBusy = true
        Task {
            do {
                try await FamilyServer.deleteAccount()
                FamilyServer.disconnect()
                refresh()
            } catch {
                serverProblem = error.localizedDescription
            }
            isBusy = false
        }
    }

    private func connect() {
        isBusy = true
        problem = nil
        Task {
            do {
                _ = try await FamilyServer.redeem(code: code)
                code = ""
                refresh()
            } catch {
                problem = error.localizedDescription
            }
            isBusy = false
        }
    }
}

extension View {
    /// Nalog na serveru nije obrisan: pokušaj ponovo, ili nastavi samo na telefonu i javi se podršci.
    func serverProblemAlert(_ problem: Binding<String?>, phoneOnly: String, note: String = "", retry: @escaping () -> Void, onPhoneOnly: @escaping () -> Void) -> some View {
        alert(
            L("Nalog na serveru nije obrisan"),
            isPresented: Binding(get: { problem.wrappedValue != nil }, set: { if !$0 { problem.wrappedValue = nil } }),
            presenting: problem.wrappedValue
        ) { _ in
            Button(L("Pokušaj ponovo"), action: retry)
            Button(phoneOnly, role: .destructive, action: onPhoneOnly)
            Button(L("Otkaži"), role: .cancel) {}
        } message: { reason in
            Text(L("\(reason) Ako nastaviš samo na telefonu, piši na support@workfreak.me da obrišemo i nalog.") + note)
        }
    }
}
