import PhotosUI
import SwiftData
import SwiftUI

/// Razgovor sa asistentom. Leži na tamnoj podlozi i vidi se kad se stranica podigne.
struct AssistantView: View {
    let store: AssistantStore
    let health: HealthStore
    let calendar: CalendarStore
    var start: AssistantStart = .voice
    /// Donji razmak trake dok nema tastature. Ljuska ga zadaje tako da narandžasto dugme stoji tačno gde i u donjoj traci.
    var barInset: CGFloat = 8
    /// Otvara Nalog, gde se vidi šta asistent zna. Razgovor ostaje otvoren ispod.
    var openAccount: () -> Void = {}
    var navigate: (Page) -> Void
    var onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Query(filter: Meal.recent, sort: \Meal.date, order: .reverse) private var meals: [Meal]
    @Query(filter: ExerciseLog.recent, sort: \ExerciseLog.day, order: .reverse) private var logs: [ExerciseLog]

    @State private var speech = SpeechRecognizer()
    @State private var draft = ""
    @State private var typing = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var attachment: UIImage?
    @State private var showPicker = false
    @State private var showCamera = false
    /// Mikrofon se upravo uključuje; dugme već pokazuje „stani", da se ne menja dvaput.
    @State private var starting = false
    /// Poruka na kojoj je držanje otvorilo oznaku i meni.
    @State private var held: UUID?
    /// Poruka koja je upravo kopirana; kratko nosi kvačicu.
    @State private var copied: UUID?
    @Environment(SwipeLock.self) private var swipeLock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var follow = ScrollFollow()

    /// Izgovoreno, još neposlato. Vidi se gore u razgovoru kao poruka u nastajanju.
    private var spoken: String {
        typing ? "" : speech.transcript
    }

    private var listening: Bool {
        !typing && speech.isListening
    }

    private var canSendTyped: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            conversation
            if let attachment {
                attachmentChip(attachment)
            }
            if !typing, let problem = speech.problem {
                speechNotice(problem)
                    .transition(.opacity)
            }
            bar
        }
        .animation(.snappy(duration: 0.25), value: speech.problem)
        .animation(.snappy(duration: 0.25), value: typing)
        .animation(.snappy(duration: 0.25), value: attachment == nil)
        .foregroundStyle(Theme.ground)
        .task {
            store.prepare()
            // Dok je razgovor bio zatvoren, obrok ili serije su mogli da se promene na stranici.
            store.syncCards()
            drain()
            switch start {
            case .idle:
                // Potez nagore otvara samo razgovor; glas ili kucanje bira pametno dugme.
                break
            case .voice:
                starting = true
                // Mikrofon kreće kad se stranica već podigla, da pokretanje zvuka ne zastavi otvaranje.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await speech.start()
                starting = false
            case .typing:
                typing = true
                focused = true
            case .camera:
                typing = true
                if CameraPicker.isAvailable {
                    showCamera = true
                } else {
                    showPicker = true
                }
            case .gallery:
                typing = true
                showPicker = true
            case .week:
                await openWeek()
            }
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let image {
                    attachment = image
                }
                showCamera = false
            }
            .ignoresSafeArea()
        }
        .onDisappear {
            speech.stop()
        }
        // Poruka koja je čekala odlazi čim asistent završi prethodnu.
        .onChange(of: store.isBusy) { _, busy in
            if !busy {
                drain()
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    attachment = image
                }
                pickerItem = nil
            }
        }
    }

    // MARK: Razgovor

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                messages
                    .onGeometryChange(for: ScrollSpot.self) { ScrollSpot($0) } action: { spot in
                        if follow.moved(to: spot), staysAtEnd { toEnd(proxy) }
                    }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            // Dodir bilo gde u razgovoru sklanja oznaku.
            .simultaneousGesture(TapGesture().onEnded { held = nil }, including: held == nil ? .subviews : .all)
            // Razgovor se otvara na kraju, kod današnjih poruka; raniji dan je iznad.
            // Kratak razgovor i dalje počinje od vrha, kao do sada.
            .modifier(OpensAtEnd())
            // Posle učitavanja drugog dana lista se gradi iznova, pa opet staje na kraj.
            .id(store.loads)
            .onAppear {
                proxy.scrollTo("end", anchor: .bottom)
            }
            .onChange(of: store.waiting.count) { _, _ in toEnd(proxy) }
            .onChange(of: store.items.count) { _, _ in toEnd(proxy) }
            .onChange(of: store.isBusy) { _, _ in toEnd(proxy) }
            // Ko krene da kuca ili doda sliku, nastavlja razgovor, pa se vraća na poslednju poruku i sa starijih.
            .onChange(of: focused) { _, isOn in
                if isOn { toEnd(proxy) }
            }
            .onChange(of: draft) { _, text in
                if !text.isEmpty, !follow.atEnd { toEnd(proxy) }
            }
            .onChange(of: attachment == nil) { _, isEmpty in
                if !isEmpty { toEnd(proxy) }
            }
            .onChange(of: store.editingCard) { _, id in
                // Kartica otvorena za izmenu poraste; razgovor se pomeri samo koliko treba da cela stane.
                guard let id else { return }
                withAnimation(.snappy(duration: 0.25)) {
                    proxy.scrollTo(id)
                }
            }
            .onChange(of: spoken) { _, _ in
                follow.atEnd = true
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }

    private var messages: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !store.earlier.isEmpty {
                // Raniji dan: vidi se, ali je samo zapis.
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.earlierLabel)
                        .font(.app(.captionStrong))
                        .foregroundStyle(Theme.suggestionMuted)
                        .frame(maxWidth: .infinity)
                        .opacity(0.45)
                    ForEach(store.earlier) { item in
                        bubble(item)
                            .opacity(held == item.id || copied == item.id ? 1 : 0.45)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L("\(store.earlierLabel), samo za čitanje"))
            }
            if !store.earlier.isEmpty || !store.items.isEmpty || store.canRestore {
                todayDivider
            }
            if store.items.isEmpty {
                intro
                    .transition(.opacity)
            }
            ForEach(store.items) { item in
                bubble(item)
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
            if store.isBusy {
                thinkingBubble
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
            // Poruke iz reda stoje ispod odgovora koji se čeka, pa odgovor stiže na svoje mesto.
            ForEach(store.waiting) { message in
                waitingBubble(message)
                    .transition(.opacity)
            }
            if !spoken.isEmpty {
                spokenBubble
                    .transition(.opacity)
            }
            Color.clear
                .frame(height: 1)
                .id("end")
        }
        .padding(.horizontal, Space.page)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .animation(.snappy(duration: 0.25), value: store.items.count)
        .animation(.snappy(duration: 0.25), value: store.waiting.count)
        .animation(.snappy(duration: 0.25), value: store.isBusy)
        .animation(.snappy(duration: 0.2), value: spoken.isEmpty)
    }

    /// Kad se visina promeni, razgovor ostaje na kraju. Ne pomera se dok je tekst označen ni dok se menja neka ranija kartica.
    private var staysAtEnd: Bool {
        held == nil && (store.editingCard == nil || store.editingCard == store.items.last?.id)
    }

    private func toEnd(_ proxy: ScrollViewProxy) {
        follow.atEnd = true
        withAnimation(.easeOut(duration: 0.25)) {
            proxy.scrollTo("end", anchor: .bottom)
        }
    }

    /// Crta „Danas“ između ranijeg dana i današnjeg razgovora, sa dugmetom za početak ispočetka.
    /// Posle brisanja isto dugme vraća razgovor, dok se ne pošalje nova poruka.
    private var todayDivider: some View {
        let restoring = store.canRestore
        let usable = restoring || (!store.items.isEmpty && !store.isBusy)
        return HStack(spacing: 10) {
            Rectangle()
                .fill(Theme.darkTile)
                .frame(height: 1)
            Text(L("Danas"))
                .font(.app(.captionStrong))
                .foregroundStyle(Theme.suggestionMuted)
            Rectangle()
                .fill(Theme.darkTile)
                .frame(height: 1)
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    if restoring {
                        store.restoreConversation()
                    } else {
                        store.startOver()
                    }
                }
            } label: {
                Image(systemName: restoring ? "arrow.uturn.backward" : "arrow.counterclockwise")
                    .font(.symbol(14, .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.darkTile))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Dugme drži svoje mesto i kad nema šta da uradi.
            .opacity(usable ? 1 : 0)
            .allowsHitTesting(usable)
            .accessibilityHidden(!usable)
            .accessibilityLabel(restoring ? L("Vrati današnji razgovor") : L("Počni današnji razgovor ispočetka"))
        }
    }

    /// Poruka koja čeka da asistent završi prethodnu: isti oblik kao poslata, bleđa, sa satom.
    private func waitingBubble(_ message: WaitingMessage) -> some View {
        HStack {
            Spacer(minLength: 44)
            HStack(spacing: Space.row) {
                Image(systemName: "clock")
                    .font(.symbol(13, .bold))
                Text(message.text.isEmpty ? L("Slika") : message.text)
                    .font(.app(.reading))
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(Theme.peach))
            .opacity(0.6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("Čeka u redu: ") + (message.text.isEmpty ? L("slika") : message.text))
    }

    /// Dok asistent razmišlja: oblačić njegovog odgovora sa slovom kroz koje prolazi svetlost.
    private var thinkingBubble: some View {
        HStack {
            WaitingLetter()
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(Theme.darkTile))
            Spacer(minLength: 44)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Asistent razmišlja"))
    }

    /// Poruka dok se izgovara: isto mesto i oblik kao poslata, samo bleđa dok nije poslata.
    private var spokenBubble: some View {
        HStack {
            Spacer(minLength: 44)
            Text(spoken)
                .font(.app(.reading))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(Theme.peach))
                .opacity(0.7)
        }
        .accessibilityLabel(L("Izgovoreno, još nije poslato: ") + spoken)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: Space.row) {
            HStack(spacing: Space.row) {
                chip(L("Kako stojim danas?"))
                chip(L("Šta da jedem sledeće?"))
            }
            // Pregled računa telefon, pa ovo pitanje ne čeka asistenta.
            chip(L("Kako mi ide nedelja?")) { showWeek(asked: L("Kako mi ide nedelja?")) }
        }
    }

    // MARK: Nedelja

    private var week: WeekReview? {
        WeekReview.make(start: WeekReview.ready() ?? WeekReview.subject(), health: health, meals: meals, logs: logs)
    }

    private func showWeek(asked question: String? = nil) {
        if let week {
            store.showWeek(week, question: question)
        } else {
            store.say(L("Za pregled nedelje još nema dovoljno podataka. Upiši obroke bar tri dana."), question: question)
        }
    }

    /// Sa početne ili iz obaveštenja. Ako je aplikacija tek pokrenuta, prvo sačeka brojeve iz Apple Health-a, najviše šest sekundi.
    private func openWeek() async {
        for _ in 0..<20 where health.status == .idle || health.status == .loading {
            try? await Task.sleep(for: .milliseconds(300))
        }
        guard !Task.isCancelled else { return }
        showWeek()
    }

    private func chip(_ text: String, action: (() -> Void)? = nil) -> some View {
        Button {
            speech.stop()
            speech.reset()
            if let action { action() } else { send(text) }
        } label: {
            Text(text)
                .font(.app(.action))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(Theme.darkTile))
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
    }

    @ViewBuilder
    private func bubble(_ item: ChatItem) -> some View {
        switch item.role {
        case .user:
            HStack {
                Spacer(minLength: 44)
                VStack(alignment: .trailing, spacing: 6) {
                    if let image = item.image {
                        Color.clear
                            .frame(width: 150, height: 110)
                            .background {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                            }
                            .clipShape(RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous))
                            .accessibilityLabel(L("Poslata slika"))
                    }
                    if !item.text.isEmpty {
                        Text(item.text)
                            .font(.app(.reading))
                            .modifier(selection(item, ink: Theme.ink, tint: Theme.ink))
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(Theme.peach))
                .modifier(holding(item, text: item.text))
            }
        case .assistant:
            HStack {
                RevealText(text: item.text, color: Theme.ground, animate: !item.revealed) {
                    store.markRevealed(item.id)
                }
                .font(.app(.reading))
                .modifier(selection(item, ink: Theme.ground, tint: Theme.accent))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(Theme.darkTile))
                // Dok se odgovor ispisuje, držanje ne radi ništa: kopirala bi se polovina.
                .modifier(holding(item, text: item.revealed ? item.text : ""))
                Spacer(minLength: 44)
            }
        case .action:
            SwipeRow(
                trailing: item.undo == nil ? nil : SwipeAction(symbol: "arrow.uturn.backward", label: L("Poništi"), tint: Theme.butter) {
                    store.undo(item, context: context)
                },
                cornerRadius: Radius.bubble
            ) {
                HStack(spacing: 10) {
                    Image(systemName: item.undone ? "arrow.uturn.backward.circle" : item.symbol)
                        .font(.symbol(20))
                    Text(item.text)
                        .font(.app(.value))
                        .strikethrough(item.undone)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if item.undo != nil {
                        Button {
                            swipeLock.tap { store.undo(item, context: context) }
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.symbol(15, .bold))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("Poništi"))
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.leading, 12)
                .padding(.trailing, 6)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(item.undone ? Theme.navIdle : Theme.sage))
            }
        case .card:
            if let card = item.card {
                cardView(item, card)
                    .background {
                        if held == item.id {
                            CardMenu(text: card.plainText, onCopy: { confirmCopy(item.id) }, onEnd: { release(item.id) })
                        }
                    }
                    .modifier(holding(item, text: card.plainText))
            }
        case .week:
            if let review = item.week {
                WeekCard(
                    review: review,
                    offered: item.offered,
                    live: store.items.contains { $0.id == item.id },
                    onAccept: { withAnimation(.snappy(duration: 0.25)) { store.acceptWeek(item.id) } },
                    onOther: { withAnimation(.snappy(duration: 0.25)) { store.otherWeekChange(item.id) } },
                    onUndo: { withAnimation(.snappy(duration: 0.25)) { store.undoWeek(item.id) } },
                    onDrop: { withAnimation(.snappy(duration: 0.25)) { store.dropDeal(item.id) } }
                )
                .modifier(holding(item, text: review.plainText))
            }
        case .problem:
            Text(item.text)
                .font(.app(.body))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous).fill(Theme.butter))
        }
    }

    // MARK: Kopiranje

    private func selection(_ item: ChatItem, ink: Color, tint: Color) -> MessageSelection {
        MessageSelection(on: held == item.id, text: item.text, ink: ink, tint: tint, onCopy: { confirmCopy(item.id) }, onEnd: { release(item.id) })
    }

    private func holding(_ item: ChatItem, text: String) -> MessageHold {
        MessageHold(text: text, copied: copied == item.id, onHold: {
            guard held != item.id else { return }
            Haptics.press()
            held = item.id
        }, onCopy: {
            UIPasteboard.general.string = text
            confirmCopy(item.id)
        })
    }

    private func release(_ id: UUID) {
        if held == id { held = nil }
    }

    /// Kvačica na poruci stoji sekundu i po.
    private func confirmCopy(_ id: UUID) {
        withAnimation(.snappy(duration: 0.2)) { copied = id }
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            if copied == id {
                withAnimation(.snappy(duration: 0.2)) { copied = nil }
            }
        }
    }

    // MARK: Kartica sa radnjama

    /// Kartica o obroku ili serijama. Dva dugmeta su uvek na istom mestu: levo izmena, desno glavna radnja.
    private func cardView(_ item: ChatItem, _ card: ChatCard) -> some View {
        let status = card.live
        let gone = status == .deleted
        let open = card.editing && !gone
        let shape = RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
        return VStack(spacing: 8) {
            HStack(spacing: Space.row) {
                Image(systemName: cardSymbol(card))
                    .font(.symbol(15))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(gone ? Color.white.opacity(0.12) : Theme.card))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.title)
                        .font(.app(.value))
                        .strikethrough(gone)
                        // Beleška je cela rečenica o korisniku, pa sme u više redova.
                        .lineLimit(card.kind == .note ? 3 : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(card.detail)
                        .font(.app(.note))
                        .monospacedDigit()
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                if card.frozen {
                    // Zapis iz ranijeg razgovora nema dugmad.
                    EmptyView()
                } else if card.kind == .note {
                    if status == .saved {
                        cardButton(symbol: "person.fill", label: L("Otvori u Nalogu šta asistent zna"), fill: Theme.card, ink: Theme.ink) {
                            openAccount()
                        }
                    }
                } else if !gone {
                    cardButton(
                        symbol: open ? "checkmark" : "pencil",
                        label: open ? L("Gotovo sa izmenom") : L("Izmeni"),
                        fill: open ? Theme.ink : Theme.card,
                        ink: open ? Theme.card : Theme.ink
                    ) {
                        withAnimation(.snappy(duration: 0.25)) {
                            store.toggleCardEdit(item.id)
                        }
                    }
                }
                if !card.frozen {
                    cardMainButton(item, status)
                }
            }
            if open {
                VStack(spacing: 6) {
                    ForEach(card.rows) { row in
                        cardRow(item, row, showsKcal: card.kind == .meal)
                    }
                }
                .transition(.opacity)
            }
            if card.kind == .meal, card.isToday, item.id == footerCard {
                HStack(spacing: 6) {
                    Image(systemName: "flame")
                        .font(.symbol(12, .bold))
                        .accessibilityHidden(true)
                    Text(leftText(card, status))
                        .font(.app(.label))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Spacer(minLength: 0)
                }
                .padding(.leading, 4)
                .padding(.bottom, 2)
                .transition(.opacity)
            }
        }
        .foregroundStyle(gone ? Theme.suggestionMuted : Theme.ink)
        .padding(.leading, 10)
        .padding([.vertical, .trailing], 8)
        .background(shape.fill(status == .draft ? Theme.ground : gone ? Theme.darkTile : card.kind == .note ? Theme.lilac : Theme.sage))
        .overlay {
            if status == .draft {
                shape.strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
        .animation(.snappy(duration: 0.25), value: status)
        .animation(.snappy(duration: 0.25), value: store.confirming.contains(item.id))
    }

    private func cardSymbol(_ card: ChatCard) -> String {
        switch card.kind {
        case .meal: return "fork.knife"
        case .sets: return "dumbbell.fill"
        case .note: return "bookmark.fill"
        }
    }

    /// Kartica koja nosi red o tome koliko ostaje za danas: ona koja je otvorena za izmenu, inače poslednja kartica obroka.
    private var footerCard: UUID? {
        if let open = store.editingCard, store.items.contains(where: { $0.id == open && $0.card?.kind == .meal }) {
            return open
        }
        return store.items.last { $0.card?.kind == .meal && $0.card?.frozen == false && $0.card?.isToday == true }?.id
    }

    /// Koliko ostaje za danas, iz baze, pa se menja sa svakom izmenom na kartici. Kod predloga: koliko bi ostalo kad se doda.
    private func leftText(_ card: ChatCard, _ status: ChatCard.Status) -> String {
        var left = Plan.kcalGoal - meals.eatenToday.totalKcal
        if status == .draft {
            left -= card.total(\.kcal)
        }
        let body = left >= 0 ? L("ostaje \(Fmt.number(left)) kcal") : L("preko cilja \(Fmt.number(-left)) kcal")
        if status == .draft {
            return L("Sa ovim ") + body
        }
        return body.prefix(1).uppercased() + body.dropFirst()
    }

    /// Glavna radnja zavisi od stanja: predlog se dodaje, upisano se briše, obrisano se vraća.
    @ViewBuilder
    private func cardMainButton(_ item: ChatItem, _ status: ChatCard.Status) -> some View {
        let act = {
            withAnimation(.snappy(duration: 0.25)) {
                store.cardMain(item.id, context: context)
            }
        }
        if store.confirming.contains(item.id) {
            cardButton(symbol: "checkmark", label: L("Dodato"), fill: Theme.ink, ink: Theme.card, action: {})
                .allowsHitTesting(false)
        } else {
            switch status {
            case .draft:
                cardButton(symbol: "plus", label: L("Dodaj"), fill: Theme.accent, ink: Theme.ink, action: act)
            case .saved:
                cardButton(symbol: "trash", label: L("Obriši"), fill: Theme.card, ink: Theme.ink, action: act)
            case .deleted:
                cardButton(symbol: "arrow.uturn.backward", label: L("Vrati"), fill: Color.white.opacity(0.16), ink: Theme.card, action: act)
            }
        }
    }

    private func cardButton(symbol: String, label: String, fill: Color, ink: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.symbol(16, .bold))
                .foregroundStyle(ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(fill))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Red izmene: naziv, minus, količina, plus i, kod obroka, kalorije te stavke.
    private func cardRow(_ item: ChatItem, _ row: ChatCard.Row, showsKcal: Bool) -> some View {
        HStack(spacing: 4) {
            Text(row.name)
                .font(.app(.label))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(row.amount > 0 ? Theme.ink : Theme.navIdle)
            Spacer(minLength: 4)
            stepButton(symbol: "minus", label: L("Manje: \(row.name)")) {
                store.stepCard(item.id, row: row.id, by: -1, context: context)
            }
            Text(row.amountText)
                .font(.app(.value))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 56)
                .contentTransition(.numericText())
            stepButton(symbol: "plus", label: L("Više: \(row.name)")) {
                store.stepCard(item.id, row: row.id, by: 1, context: context)
            }
            if showsKcal {
                Text(Fmt.number(Int(row.share(\.kcal).rounded())))
                    .font(.app(.label))
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, alignment: .trailing)
                    .contentTransition(.numericText())
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 2)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Theme.card))
    }

    private func stepButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                action()
            }
        } label: {
            Image(systemName: symbol)
                .font(.symbol(14, .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.ground))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func attachmentChip(_ image: UIImage) -> some View {
        HStack(spacing: 10) {
            Color.clear
                .frame(width: 44, height: 44)
                .background {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous))
            Spacer(minLength: 0)
            Button {
                attachment = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.symbol(13, .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Ukloni sliku"))
        }
        .padding(.leading, 8)
        .background(RoundedRectangle(cornerRadius: Radius.box, style: .continuous).fill(Theme.darkTile))
        .padding(.horizontal, Space.page)
        .padding(.bottom, 8)
    }

    /// Kratka poruka o glasu. Kad fali dozvola, dodir vodi pravo u podešavanja aplikacije.
    private func speechNotice(_ problem: String) -> some View {
        Button {
            if speech.needsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: Space.row) {
                Image(systemName: "mic.slash.fill")
                    .font(.symbol(14))
                Text(problem)
                    .font(.app(.action))
                    .multilineTextAlignment(.leading)
                if speech.needsSettings {
                    Image(systemName: "gearshape.fill")
                        .font(.symbol(13))
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(Theme.butter))
        }
        .buttonStyle(.plain)
        .allowsHitTesting(speech.needsSettings)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.page)
        .padding(.bottom, 8)
        .accessibilityLabel(speech.needsSettings ? problem + L(". Otvori podešavanja.") : problem)
    }

    // MARK: Traka

    /// Dugmad stoje gde i dugmad donje trake: ista ivica, ista visina, narandžasto desno.
    /// Između je talas glasa ili polje za kucanje.
    private var bar: some View {
        HStack(alignment: .bottom, spacing: Space.row) {
            HStack(spacing: 4) {
                roundButton(symbol: "xmark", label: L("Zatvori asistenta")) {
                    close()
                }
                if typing {
                    Menu {
                        Button {
                            if CameraPicker.isAvailable {
                                showCamera = true
                            } else {
                                showPicker = true
                            }
                        } label: {
                            Label(L("Slikaj"), systemImage: "camera")
                        }
                        Button {
                            showPicker = true
                        } label: {
                            Label(L("Izaberi sliku"), systemImage: "photo")
                        }
                    } label: {
                        roundLabel(symbol: "plus")
                    }
                    .accessibilityLabel(L("Dodaj sliku"))
                } else {
                    roundButton(symbol: "keyboard", label: L("Pređi na kucanje")) {
                        speech.stop()
                        draft = speech.transcript
                        speech.reset()
                        typing = true
                        focused = true
                    }
                }
            }
            .padding(.bottom, 4)

            if typing {
                TextField("", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.app(.reading))
                    .focused($focused)
                    .tint(Theme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).fill(Theme.darkTile))
                    .padding(.bottom, 4)
                    .accessibilityLabel(L("Poruka"))
            } else {
                VoiceWave(level: speech.level, active: listening)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(listening ? L("Slušam") : L("Mikrofon je isključen"))
            }

            Button {
                mainAction()
            } label: {
                Image(systemName: mainSymbol)
                    .font(.symbol(21))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Theme.accent))
                    .background {
                        // Prsten oko dugmeta diše sa glasom dok mikrofon sluša.
                        Circle()
                            .fill(Theme.accent.opacity(0.3))
                            .scaleEffect(ringScale)
                            .animation(.easeOut(duration: 0.14), value: ringScale)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(mainLabel)
        }
        .padding(.horizontal, Space.page)
        .padding(.top, 6)
        .padding(.bottom, focused ? 8 : barInset)
        .animation(.snappy(duration: 0.25), value: focused)
        // Potez nadole po traci zatvara razgovor, kao što ga potez nagore otvara.
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let move = value.translation
                    if move.height > 44, abs(move.height) > abs(move.width) * 1.5 {
                        close()
                    }
                }
        )
    }

    private var ringScale: CGFloat {
        guard listening else { return 1 }
        return reduceMotion ? 1.14 : 1.1 + 0.3 * CGFloat(speech.level)
    }

    /// Pametno dugme: strelica kad ima šta da se pošalje, „stani" dok mikrofon sluša, inače mikrofon.
    private var mainSymbol: String {
        if typing {
            return canSendTyped ? "arrow.up" : "mic.fill"
        }
        if !spoken.isEmpty || attachment != nil {
            return "arrow.up"
        }
        return listening || starting ? "stop.fill" : "mic.fill"
    }

    private var mainLabel: String {
        if mainSymbol == "arrow.up" { return L("Pošalji") }
        return listening ? L("Prekini slušanje") : L("Govori")
    }

    private func mainAction() {
        Haptics.tap()
        if typing {
            if canSendTyped {
                send(draft)
                draft = ""
            } else {
                focused = false
                typing = false
                Task { await speech.start() }
            }
        } else if !spoken.isEmpty || attachment != nil {
            speech.stop()
            let said = speech.transcript
            speech.reset()
            send(said)
        } else if speech.isListening {
            speech.stop()
        } else if !starting {
            Task { await speech.start() }
        }
    }

    private func send(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty || attachment != nil else { return }
        let image = attachment
        attachment = nil
        if store.isBusy {
            // Asistent još radi: poruka čeka u redu i odlazi čim on završi.
            store.waiting.append(WaitingMessage(text: clean, image: image))
            Haptics.tap()
        } else {
            deliver(text: clean, image: image)
        }
    }

    private func deliver(text: String, image: UIImage?) {
        store.week = week
        // Stanje aplikacije se čita u trenutku slanja, pa i poruka iz reda nosi sveže brojeve.
        let snapshot = AssistantContext.snapshot(health: health, meals: meals, logs: logs, context: context, busy: calendar.busyLine, minimal: MinimalDay.line(MinimalDay.reason(sleep: health.today(.sleep), busyMinutes: calendar.busyMinutes)))
        Task {
            await store.send(text: text, image: image, snapshot: snapshot, context: context, navigate: navigate)
        }
    }

    private func drain() {
        guard !store.isBusy, !store.waiting.isEmpty else { return }
        let next = store.waiting.removeFirst()
        deliver(text: next.text, image: next.image)
    }

    private func close() {
        speech.stop()
        focused = false
        onClose()
    }

    private func roundButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            roundLabel(symbol: symbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func roundLabel(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.symbol(16))
            .foregroundStyle(Theme.ground)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Theme.darkTile))
    }
}

/// Talas glasa: stubići čija visina prati jačinu sa mikrofona. Kad mikrofon ne sluša, ostaju tačkice.
struct VoiceWave: View {
    let level: Double
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Jačina stiže u skokovima; ovde se pretapa da stubići ne seckaju.
    @State private var shown: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active || reduceMotion)) { timeline in
            VoiceWaveShape(
                level: active ? shown : 0,
                time: timeline.date.timeIntervalSinceReferenceDate,
                moving: active && !reduceMotion
            )
            .fill(active ? Theme.accent : Theme.navIdle.opacity(0.6))
        }
        .onChange(of: level) { _, value in
            withAnimation(.linear(duration: 0.12)) { shown = value }
        }
        .onChange(of: active) { _, isActive in
            if !isActive {
                withAnimation(.easeOut(duration: 0.2)) { shown = 0 }
            }
        }
    }
}

struct VoiceWaveShape: Shape {
    var level: Double
    var time: Double
    var moving: Bool

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let barWidth: CGFloat = 3
        let gap: CGFloat = 4
        let count = max(1, Int((rect.width + gap) / (barWidth + gap)))
        let used = CGFloat(count) * (barWidth + gap) - gap
        let startX = rect.minX + (rect.width - used) / 2
        var path = Path()
        for index in 0..<count {
            let position = count > 1 ? Double(index) / Double(count - 1) : 0.5
            // Sredina talasa je viša od krajeva.
            let envelope = 0.35 + 0.65 * sin(position * Double.pi)
            // Svaki stubić ima svoj ritam, da talas ne izgleda kao jedan blok.
            let wobble = moving ? 0.55 + 0.45 * sin(time * Double(5 + index % 5) + Double(index) * 1.7) : 0.8
            // I u tišini se vidi da mikrofon sluša.
            let idle = moving ? 0.08 + 0.05 * sin(time * 2.2 + Double(index) * 0.6) : 0
            let amount = min(1, max(idle, level * envelope * wobble))
            let height = max(barWidth, rect.height * CGFloat(amount))
            let x = startX + CGFloat(index) * (barWidth + gap)
            let bar = CGRect(x: x, y: rect.midY - height / 2, width: barWidth, height: height)
            path.addRoundedRect(in: bar, cornerSize: CGSize(width: barWidth / 2, height: barWidth / 2))
        }
        return path
    }
}

/// Odgovor koji se ispisuje reč po reč. Oblačić odmah zauzme mesto za ceo tekst, pa ništa ne skače dok reči stižu.
struct RevealText: View {
    let text: String
    let color: Color
    /// Ispisuje se samo prvi put; već viđen odgovor se prikazuje ceo.
    let animate: Bool
    var onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var finished = false

    /// Reč sa razmakom iza nje, da prelomi redova ostanu isti kao u celom tekstu.
    private var pieces: [String] {
        var result: [String] = []
        var current = ""
        var inSpace = false
        for character in text {
            let space = character.isWhitespace
            if !space && inSpace {
                result.append(current)
                current = ""
            }
            current.append(character)
            inSpace = space
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// Kraći odgovor ide reč po reč sporije, duži brže: ceo stane u najviše oko tri sekunde.
    private func step(_ count: Int) -> Double {
        min(0.055, 3.0 / Double(max(1, count)))
    }

    private let fade = 0.28

    var body: some View {
        Group {
            if !animate || finished || reduceMotion {
                Text(text)
                    .foregroundStyle(color)
            } else {
                let words = pieces
                let gap = step(words.count)
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let elapsed = start.map { timeline.date.timeIntervalSince($0) } ?? 0
                    Text(styled(words, elapsed: elapsed, gap: gap))
                }
                .task {
                    start = .now
                    let total = Double(words.count) * gap + fade
                    try? await Task.sleep(for: .seconds(total))
                    finished = true
                    onDone()
                }
            }
        }
        .accessibilityLabel(text)
    }

    private func styled(_ words: [String], elapsed: Double, gap: Double) -> AttributedString {
        var result = AttributedString()
        for (index, word) in words.enumerated() {
            var part = AttributedString(word)
            let progress = (elapsed - Double(index) * gap) / fade
            part.foregroundColor = color.opacity(min(1, max(0, progress)))
            result.append(part)
        }
        return result
    }
}

/// Preko običnog teksta poruke stane isti tekst koji može da se označi. Običan i dalje drži mesto.
private struct MessageSelection: ViewModifier {
    let on: Bool
    let text: String
    let ink: Color
    let tint: Color
    var onCopy: () -> Void
    var onEnd: () -> Void

    func body(content: Content) -> some View {
        content
            .opacity(on ? 0 : 1)
            .overlay {
                if on {
                    SelectedText(text: text, ink: UIColor(ink), tint: UIColor(tint), onCopy: onCopy, onEnd: onEnd)
                        // Tačna širina najdužeg reda zna da se zaokruži naniže i prelomi ga.
                        .padding(.trailing, -1)
                }
            }
    }
}

/// Držanje poruke i kvačica posle kopiranja.
private struct MessageHold: ViewModifier {
    /// Prazno dok nema šta da se kopira.
    let text: String
    let copied: Bool
    var onHold: () -> Void
    var onCopy: () -> Void

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if copied {
                    Image(systemName: "checkmark")
                        .font(.symbol(11, .black))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.sage))
                        .offset(x: 6, y: -8)
                        .transition(.scale.combined(with: .opacity))
                        .accessibilityHidden(true)
                }
            }
            .onLongPressGesture(minimumDuration: 0.4) {
                if !text.isEmpty { onHold() }
            }
            .accessibilityAction(named: Text(L("Kopiraj"))) {
                if !text.isEmpty { onCopy() }
            }
    }
}

/// Visina razgovora, visina prostora za njega i koliko je kraj ispod vidljivog dela.
private struct ScrollSpot: Equatable {
    let content: CGFloat
    let viewport: CGFloat
    let below: CGFloat

    init(_ proxy: GeometryProxy) {
        let visible = proxy.bounds(of: .scrollView) ?? .zero
        content = proxy.size.height
        viewport = visible.height
        below = proxy.size.height - visible.maxY
    }
}

/// Da li razgovor stoji na poslednjoj poruci. Tastatura, slika ili duži odgovor to ne menjaju; menja samo potez nagore, ka starijim porukama.
private final class ScrollFollow {
    var atEnd = true
    private var last: ScrollSpot?

    /// `true` kad se visina promenila, a razgovor treba da ostane na kraju.
    func moved(to new: ScrollSpot) -> Bool {
        defer { last = new }
        guard let old = last else { return false }
        guard abs(old.content - new.content) < 0.5, abs(old.viewport - new.viewport) < 0.5 else { return atEnd }
        if new.below < 40 {
            atEnd = true
        } else if new.below > old.below {
            atEnd = false
        }
        return false
    }
}

/// Lista se otvara na svom kraju, a ono što stane na ekran ostaje poravnato uz vrh.
private struct OpensAtEnd: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.defaultScrollAnchor(.bottom, for: .initialOffset)
        } else {
            content
        }
    }
}
