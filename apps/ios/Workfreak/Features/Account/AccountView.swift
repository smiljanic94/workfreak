import SwiftData
import SwiftUI

/// Nalog iza avatara: ista podešavanja kao pri prvom pokretanju, asistent, prekidači i podaci.
struct AccountView: View {
    let health: HealthStore
    /// Prazni otvoreni razgovor i posle zatvaranja Naloga vraća prvo pokretanje. Poziva se pre brisanja baze, da kartice ne drže obrisane obroke.
    var onErase: () -> Void = {}
    /// Brisanje traje ili čeka odluku. Dotle dodir na vidžet ne sme da skloni Nalog.
    @Binding var busy: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @AppStorage("profile.weight") private var weight = Plan.Defaults.weight
    @AppStorage("profile.height") private var height = Plan.Defaults.height
    @AppStorage("profile.target") private var target = Plan.Defaults.target
    @AppStorage("profile.weeks") private var weeks = Plan.Defaults.weeks
    @AppStorage(Plan.maintainKey) private var maintain = false
    @AppStorage("plan.kcal") private var planKcal = Plan.Defaults.kcal
    @AppStorage("plan.protein") private var planProtein = Plan.Defaults.protein
    @AppStorage("reminders.on") private var remindersOn = false
    @AppStorage("today.showBurn") private var showBurn = true

    @State private var link = AssistantLink.current
    /// Čita se da se red Asistent osveži i kad se promeni samo pristanak.
    @AppStorage(KeychainStore.changeKey) private var linkVersion = 0
    @State private var isErasing = false
    /// Zašto nalog na serveru nije obrisan.
    @State private var eraseProblem: String?
    @State private var confirmDelete = false
    @State private var showMemoryInfo = false
    /// Poslednja obrisana beleška i mesto gde je bila, za jedno vraćanje.
    @State private var removedNote: MemoryNote?
    @State private var removedIndex = 0

    /// Znak, ime i verzija na dnu Naloga.
    private var brand: some View {
        HStack(spacing: Space.row) {
            Image("WorkfreakMark")
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            Text("Workfreak")
                .font(.app(.value))
            Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private func short(_ value: Double) -> String {
        Fmt.number(value, digits: value == value.rounded() ? 0 : 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.cards) {
                    profile
                    assistant
                    agents
                    memory
                    switches
                    SourcesCard()
                    data
                    brand
                }
                .padding(.horizontal, Space.page)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.ground.ignoresSafeArea())
            .disabled(isErasing)
            .overlay {
                if isErasing { ProgressView().controlSize(.large) }
            }
            // Stanje veze se čita iznova pri povratku sa ekrana Asistent.
            .onAppear { link = AssistantLink.current }
            .navigationTitle(L("Nalog"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Gotovo")) { dismiss() }
                        .disabled(isErasing)
                }
            }
            // Dok se nalog na serveru briše, Nalog ostaje otvoren: inače se greška ne bi videla.
            .interactiveDismissDisabled(isErasing)
            .onChange(of: isErasing || eraseProblem != nil) { _, now in busy = now }
            .confirmationDialog(L("Obrisati sve što Workfreak zna o tebi?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Obriši sve podatke"), role: .destructive) {
                    erase()
                }
                Button(L("Otkaži"), role: .cancel) {}
            } message: {
                Text(L("Brišu se obroci, treninzi, navike, razgovori, beleške, profil, podešavanja i veza sa asistentom. Ako imaš nalog na našem serveru, briše se i on. Ovo se ne može vratiti. Podaci u Apple Health-u ostaju netaknuti."))
            }
            .serverProblemAlert($eraseProblem, phoneOnly: L("Obriši samo sa telefona"), note: AgentSync.shared.links.isEmpty ? "" : " " + L("Povezan računar može da čita poslednju kopiju dok se ona ne obriše sa servera, najviše 14 dana."), retry: erase, onPhoneOnly: erasePhone)
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .preferredColorScheme(.light)
    }

    // MARK: Brisanje

    /// Prvo nalog na serveru, dok telefon ima token, pa telefon.
    private func erase() {
        isErasing = true
        Task {
            do {
                try await AgentSync.shared.disconnectAll()
                try await FamilyServer.deleteAccount()
                erasePhone()
            } catch {
                eraseProblem = error.localizedDescription
            }
            isErasing = false
        }
    }

    private func erasePhone() {
        onErase()
        DataErase.erasePhone(context)
        dismiss()
    }

    // MARK: Ti i cilj

    private var profile: some View {
        VStack(alignment: .leading, spacing: Space.cards) {
            VStack(spacing: 0) {
                NavigationLink {
                    editor(L("O tebi")) { ProfileFields() }
                } label: {
                    row(symbol: "figure.stand", tint: Theme.sky, title: L("O tebi"), value: "\(short(weight)) kg · \(height) cm")
                }
                .buttonStyle(.plain)
                Rectangle()
                    .fill(Theme.ground)
                    .frame(height: 1)
                    .padding(.horizontal, 14)
                NavigationLink {
                    editor(L("Cilj i plan")) { GoalFields() }
                } label: {
                    row(symbol: "flag.fill", tint: Theme.peach, title: L("Cilj i plan"), value: maintain ? L("čuvam \(short(target)) kg") : L("\(short(target)) kg za \(weeks) nedelja"))
                }
                .buttonStyle(.plain)
                Rectangle()
                    .fill(Theme.ground)
                    .frame(height: 1)
                    .padding(.horizontal, 14)
                NavigationLink {
                    editor(L("Navike")) { HabitsPanel() }
                } label: {
                    row(symbol: "target", tint: Theme.butter, title: L("Navike"), value: HabitStore.shared.habits.isEmpty ? L("još nijedna") : HabitStore.shared.habits.map(\.name).joined(separator: ", "))
                }
                .buttonStyle(.plain)
                Rectangle()
                    .fill(Theme.ground)
                    .frame(height: 1)
                    .padding(.horizontal, 14)
                LanguageMenu {
                    row(symbol: "globe", tint: Theme.lilac, title: L("Jezik"), value: AppLanguage.shared.current.nativeName)
                }
            }
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))

            HStack(spacing: Space.row) {
                planTile(Fmt.number(planKcal), L("kcal na dan treninga"))
                planTile("\(planProtein) g", L("proteina dnevno"))
            }
        }
    }

    private func editor<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding(.horizontal, Space.page)
                .padding(.top, 8)
                .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(Theme.ground.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(symbol: String, tint: Color, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.symbol(16))
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(.strong))
                Text(value)
                    .font(.app(.note))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.symbol(13, .bold))
                .foregroundStyle(Theme.navIdle)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 66)
        .contentShape(Rectangle())
    }

    private func planTile(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.app(.title))
                .monospacedDigit()
            Text(caption)
                .font(.app(.captionStrong))
                .foregroundStyle(Theme.navIdle)
        }
        .foregroundStyle(Theme.ground)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(Theme.darkTile))
        .accessibilityElement(children: .combine)
    }

    // MARK: Asistent

    private var assistant: some View {
        let _ = linkVersion
        return NavigationLink {
            editor(L("Asistent")) { AssistantConnectionPanel() }
        } label: {
            row(
                symbol: link.symbol,
                tint: link.tint(idle: Theme.butter),
                title: L("Asistent"),
                value: link.summary
            )
        }
        .buttonStyle(.plain)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    // MARK: Agenti na računaru

    private var agents: some View {
        let links = AgentSync.shared.links
        return NavigationLink {
            editor(L("Agenti")) { AgentsPanel() }
        } label: {
            row(
                symbol: "laptopcomputer",
                tint: links.contains { $0.lost } ? Theme.butter : links.isEmpty ? Theme.lilac : Theme.sage,
                title: L("Agenti"),
                value: links.isEmpty ? L("Claude Code na računaru") : links.map(\.name).joined(separator: ", ")
            )
        }
        .buttonStyle(.plain)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    // MARK: Šta asistent zna

    /// Beleške o korisniku kao balončići. Dodir briše, strelica vraća poslednju obrisanu.
    private var memory: some View {
        let notes = AssistantMemory.shared.notes
        return settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: Space.row) {
                    Image(systemName: "sparkles")
                        .font(.symbol(15, .bold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.ink))
                        .accessibilityHidden(true)
                    Text(L("Asistent zna"))
                        .font(.app(.strong))
                    Text("\(notes.count)")
                        .font(.app(.label))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .padding(.horizontal, 8)
                        .frame(minWidth: 26, minHeight: 26)
                        .background(Capsule().fill(Theme.ground))
                        .accessibilityLabel(L("Beleški: \(notes.count)"))
                    Spacer(minLength: 0)
                    // Dugme je uvek tu, samo nevidljivo, da zaglavlje ne skače kad se pojavi.
                    memoryButton(symbol: "arrow.uturn.backward", label: L("Vrati obrisanu belešku"), active: false) {
                        if let note = removedNote {
                            withAnimation(.snappy(duration: 0.25)) {
                                AssistantMemory.shared.restore(note, at: removedIndex)
                                removedNote = nil
                            }
                            Haptics.success()
                        }
                    }
                    .opacity(removedNote == nil ? 0 : 1)
                    .allowsHitTesting(removedNote != nil)
                    .accessibilityHidden(removedNote == nil)
                    memoryButton(symbol: "info", label: L("Šta su ove beleške"), active: showMemoryInfo) {
                        withAnimation(.snappy(duration: 0.25)) { showMemoryInfo.toggle() }
                    }
                }

                if showMemoryInfo {
                    Text(L("Kratke beleške iz razgovora. Idu asistentu uz svaku poruku, bez imena, adresa i kontakata. Dodir na belešku je briše."))
                        .font(.app(.note))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }

                if notes.isEmpty {
                    Text(L("Još ništa. Kad u razgovoru kažeš nešto što te opisuje, asistent ponudi da to zapamti."))
                        .font(.app(.note))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    FlowLayout(spacing: 8) {
                        ForEach(notes) { note in
                            Button {
                                removedIndex = notes.firstIndex(of: note) ?? notes.count
                                withAnimation(.snappy(duration: 0.25)) {
                                    removedNote = note
                                    AssistantMemory.shared.remove(note.id)
                                }
                                Haptics.warning()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: note.symbol)
                                        .font(.symbol(12, .bold))
                                    Text(note.text)
                                        .font(.app(.action))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(Capsule().fill(noteTint(note)))
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(note.text)
                            .accessibilityHint(L("Briše belešku"))
                        }
                    }
                }
            }
        }
    }

    private func memoryButton(symbol: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.symbol(14, .bold))
                .foregroundStyle(active ? Theme.ground : Theme.ink)
                .frame(width: 36, height: 36)
                .background(Circle().fill(active ? Theme.ink : Theme.ground))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func noteTint(_ note: MemoryNote) -> Color {
        switch note.kind {
        case "hrana": return Theme.peach
        case "trening": return Theme.sky
        case "zdravlje": return Theme.sage
        case "ritam": return Theme.lilac
        default: return Theme.butter
        }
    }

    // MARK: Prekidači

    private var switches: some View {
        settingsCard {
            VStack(spacing: 4) {
                Toggle(isOn: $remindersOn) {
                    toggleText(L("Podsetnici"), L("Kratka pitanja na koja odgovaraš dugmetom. Posle 23:00 je tišina."))
                }
                .onChange(of: remindersOn) { _, isOn in
                    if isOn {
                        Task { remindersOn = await Reminders.enable() }
                    } else {
                        Reminders.disable()
                    }
                }
                Rectangle()
                    .fill(Theme.ground)
                    .frame(height: 1)
                    .padding(.vertical, 6)
                Toggle(isOn: $showBurn) {
                    toggleText(L("Potrošnja na početnoj"), L("Red sa potrošenim kalorijama iz koraka i treninga."))
                }
            }
            .tint(Theme.accent)
        }
    }

    private func toggleText(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.app(.strong))
            Text(note)
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
        }
    }

    // MARK: Podaci

    private var data: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                settingsLabel(L("Podaci"))
                if health.status == .notAsked { ConnectHealth(health: health) }
                Text(L("Apple Health: koraci, potrošnja, treninzi, težina, san, puls, HRV i kondicija. Dozvole menjaš u Settings → Health → Data Access & Devices → Workfreak."))
                    .font(.app(.note))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Predlozi su procene i ne zamenjuju savet lekara. Workfreak je za osobe od 18 godina i starije."))
                    .font(.app(.note))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    ShareLink(L("Izvezi podatke"), item: DataExport(container: context.container), preview: SharePreview("workfreak.json"))
                        .frame(minHeight: 44)
                    // Adresa se vidi i kad telefon nema aplikaciju za poštu.
                    Link(L("Podrška: \(LegalLink.email)"), destination: LegalLink.support)
                        .frame(minHeight: 44)
                    Link(L("Politika privatnosti"), destination: LegalLink.privacy)
                        .frame(minHeight: 44)
                    Link(L("Uslovi korišćenja"), destination: LegalLink.terms)
                        .frame(minHeight: 44)
                    Button(L("Obriši sve podatke"), role: .destructive) {
                        confirmDelete = true
                    }
                    .foregroundStyle(Theme.bad)
                    .frame(minHeight: 44)
                    .disabled(isErasing)
                    .opacity(isErasing ? 0.35 : 1)
                }
                .font(.app(.value))
            }
        }
    }
}

/// Balončići u redovima koji se prelamaju kad ne staju u širinu.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let result = arrange(subviews, width: width)
        return CGSize(width: proposal.width ?? result.width, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews, width: bounds.width)
        for (index, point) in result.points.enumerated() {
            let size = subviews[index].sizeThatFits(.unspecified)
            subviews[index].place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let natural = subview.sizeThatFits(.unspecified)
            let itemWidth = min(natural.width, width)
            if x > 0, x + itemWidth > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += itemWidth + spacing
            rowHeight = max(rowHeight, natural.height)
            widest = max(widest, x - spacing)
        }
        return (points, widest, y + rowHeight)
    }
}
