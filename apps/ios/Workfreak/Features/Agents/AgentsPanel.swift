import SwiftUI

/// Računari čiji agenti čitaju i upisuju podatke. Otvara se iz Naloga.
struct AgentsPanel: View {
    @State private var pairing = false
    @State private var removing: AgentLink?
    @State private var busy = false
    /// Zašto kopija na serveru nije obrisana, i za koji računar.
    @State private var problem: (link: AgentLink, text: String)?

    private var sync: AgentSync { .shared }
    /// Sanduče otvara samo član servera. Otvoreno radi i bez toga.
    private var isMember: Bool { KeychainStore.hasToken && FamilyServer.baseURL != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("Tvoj dan u Claude Code-u"))
                        .font(.system(size: 16, weight: .heavy))
                    note(L("Agent na računaru može da vidi tvoj dan i da upiše obrok ili seriju. Dobija obroke, treninge, ciljeve i beleške iz poslednjih 90 dana."))
                    note(L("Kopija se zaključava na telefonu, a ključ imaju samo telefon i tvoj računar. Naš server je prosleđuje i ne može da je pročita. Ono što agent pročita ide firmi čiji model koristi."))
                    if isMember {
                        Button {
                            pairing = true
                        } label: {
                            Label(L("Poveži računar"), systemImage: "qrcode.viewfinder")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Theme.ground)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Capsule().fill(Theme.ink))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(L("Za ovo ti treba pozivni kod. Upiši ga u Nalogu, pod Asistent."))
                            .font(.system(size: 14, weight: .bold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Link(L("Politika privatnosti"), destination: LegalLink.privacy)
                        .font(.system(size: 14, weight: .bold))
                        .frame(minHeight: 44)
                }
            }
            ForEach(sync.links) { card($0) }
        }
        .disabled(busy)
        .sheet(isPresented: $pairing) { PairingView() }
        .confirmationDialog(L("Prekinuti vezu?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { link in
            Button(L("Prekini vezu"), role: .destructive) { disconnect(link) }
            Button(L("Otkaži"), role: .cancel) {}
        } message: { link in
            Text(L("\(link.name) više neće videti tvoje podatke. Ono što je agent već pročitao ostaje kod njega."))
        }
        .alert(L("Kopija na serveru nije obrisana"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }), presenting: problem) { failed in
            Button(L("Pokušaj ponovo")) { disconnect(failed.link) }
            Button(L("Prekini samo na telefonu"), role: .destructive) { sync.forget(failed.link.id) }
            Button(L("Otkaži"), role: .cancel) {}
        } message: { failed in
            Text(L("\(failed.text) Ako prekineš samo na telefonu, zaključana kopija se briše sa servera posle 14 dana."))
        }
    }

    private func disconnect(_ link: AgentLink) {
        busy = true
        Task {
            do {
                try await sync.disconnect(link.id)
                Haptics.success()
            } catch {
                problem = (link, error.localizedDescription)
            }
            busy = false
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func status(_ link: AgentLink) -> String {
        if link.lost { return L("Veza više ne važi. Prekini je, pa poveži računar ponovo.") }
        if let problem = sync.problems[link.id] { return problem }
        guard let last = link.lastSync else { return L("Još ništa nije poslato.") }
        return L("Poslato \(last.formatted(.relative(presentation: .named).locale(AppLanguage.shared.current.locale)))")
    }

    private func card(_ link: AgentLink) -> some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(link.lost || sync.problems[link.id] != nil ? Theme.butter : Theme.sage))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(link.name)
                            .font(.system(size: 16, weight: .heavy))
                            .lineLimit(1)
                        note(status(link))
                    }
                }
                .accessibilityElement(children: .combine)
                if !link.lost {
                    AgentRights(
                        canWrite: Binding(get: { link.canWrite }, set: { value in sync.set(link.id) { $0.canWrite = value } }),
                        sharesHealth: Binding(get: { link.sharesHealth }, set: { value in sync.set(link.id) { $0.sharesHealth = value } })
                    )
                }
                if !link.deeds.isEmpty {
                    settingsLabel(L("Šta je agent uradio"))
                    ForEach(Array(link.deeds.enumerated()), id: \.offset) { _, deed in row(deed) }
                }
                Button(L("Prekini vezu"), role: .destructive) { removing = link }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.red)
                    .frame(minHeight: 44)
            }
        }
    }

    private func row(_ deed: AgentLink.Deed) -> some View {
        let look: (symbol: String, label: String) = switch deed.kind {
        case .added: ("plus", L("Upisan obrok"))
        case .changed: ("pencil", L("Izmenjen obrok"))
        case .deleted: ("trash", L("Obrisan obrok"))
        case .sets: ("dumbbell.fill", L("Upisane serije"))
        }
        return HStack(spacing: 10) {
            Image(systemName: look.symbol)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.ground))
                .accessibilityLabel(look.label)
            VStack(alignment: .leading, spacing: 1) {
                Text(deed.name)
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
                note("\(deed.agent) · \(deed.at.formatted(.dateTime.day().month().hour().minute().locale(AppLanguage.shared.current.locale)))")
            }
            Spacer(minLength: 0)
            Text(deed.kind == .sets ? L("Serije: \(deed.amount)") : "\(Fmt.number(deed.amount)) kcal")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Šta računar sme. Isti prekidači stoje pri povezivanju i kasnije na kartici.
private struct AgentRights: View {
    @Binding var canWrite: Bool
    @Binding var sharesHealth: Bool

    var body: some View {
        VStack(spacing: 10) {
            Toggle(isOn: $canWrite) {
                text(L("Sme da menja"), L("Upisuje, ispravlja i briše obroke i serije."))
            }
            Toggle(isOn: $sharesHealth) {
                text(L("Apple Health"), L("Koraci, san i težina iz poslednje dve nedelje."))
            }
        }
        .tint(Theme.accent)
    }

    private func text(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 16, weight: .heavy))
            Text(note)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
    }
}

/// Skeniranje koda sa računara, pa potvrda: ime računara i šta sme. Ništa ne ide na server pre potvrde.
private struct PairingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var code: PairingCode?
    @State private var canWrite = true
    @State private var sharesHealth = false
    @State private var busy = false
    @State private var problem: String?
    @State private var cameraFailed = false
    #if targetEnvironment(simulator)
    @State private var typed = ""
    #endif

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if let code { confirm(code) } else { scan }
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(L("Poveži računar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Otkaži")) { dismiss() }
                        .disabled(busy)
                }
            }
            .interactiveDismissDisabled(busy)
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private var scan: some View {
        Text(L("Na računaru pokreni workfreak-mcp pair, pa skeniraj kod koji se pojavi. Skeniraj samo kod sa svog računara."))
            .font(.system(size: 14))
            .fixedSize(horizontal: false, vertical: true)
        CodeScanner(symbologies: [.qr], isValid: { PairingCode($0) != nil }, onCode: read, failed: $cameraFailed)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .accessibilityLabel(L("Kamera traži kod sa računara"))
        if cameraFailed {
            Text(L("Kamera nije dostupna. Dozvoli je u podešavanjima telefona, pod Workfreak."))
                .font(.system(size: 14, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
        }
        #if targetEnvironment(simulator)
        // Simulator nema kameru. Ovo polje ne postoji u aplikaciji na telefonu.
        TextField("workfreak-pair", text: $typed)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onSubmit { read(typed) }
        #endif
    }

    private func read(_ text: String) {
        guard let found = PairingCode(text) else { return }
        Haptics.success()
        code = found
    }

    @ViewBuilder
    private func confirm(_ code: PairingCode) -> some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Povezati \(code.computer)?"))
                    .font(.system(size: 20, weight: .heavy))
                Text(L("Agenti na ovom računaru videće tvoje obroke, treninge, ciljeve i beleške. Oni ih šalju firmi čiji model koriste."))
                    .font(.system(size: 14))
                    .fixedSize(horizontal: false, vertical: true)
                AgentRights(canWrite: $canWrite, sharesHealth: $sharesHealth)
            }
        }
        if let problem {
            Text(problem)
                .font(.system(size: 14, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
        }
        Button {
            connect(code)
        } label: {
            Text(L("Poveži i podeli"))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.ground)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(Theme.ink))
                .opacity(busy ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private func connect(_ code: PairingCode) {
        busy = true
        problem = nil
        Task {
            do {
                try await AgentSync.shared.connect(code, canWrite: canWrite, sharesHealth: sharesHealth)
                Haptics.success()
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
            busy = false
        }
    }
}
