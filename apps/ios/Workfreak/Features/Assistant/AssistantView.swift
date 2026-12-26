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
    var navigate: (Page) -> Void
    var onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \Meal.date, order: .reverse) private var meals: [Meal]
    @Query(sort: \ExerciseLog.day, order: .reverse) private var logs: [ExerciseLog]

    @State private var speech = SpeechRecognizer()
    @State private var draft = ""
    @State private var typing = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var attachment: UIImage?
    @State private var showPicker = false
    @State private var showCamera = false
    /// Mikrofon se upravo uključuje; dugme već pokazuje „stani", da se ne menja dvaput.
    @State private var starting = false
    @Environment(SwipeLock.self) private var swipeLock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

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
                VStack(alignment: .leading, spacing: 10) {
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
                    if !spoken.isEmpty {
                        spokenBubble
                            .transition(.opacity)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("end")
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 8)
                .animation(.snappy(duration: 0.25), value: store.items.count)
                .animation(.snappy(duration: 0.25), value: store.isBusy)
                .animation(.snappy(duration: 0.2), value: spoken.isEmpty)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.items.count) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo("end", anchor: .bottom)
                }
            }
            .onChange(of: store.isBusy) { _, _ in
                proxy.scrollTo("end", anchor: .bottom)
            }
            .onChange(of: spoken) { _, _ in
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
    }

    /// Dok asistent razmišlja: oblačić njegovog odgovora sa tri tačke koje se smenjuju.
    private var thinkingBubble: some View {
        HStack {
            LoadingDots(color: Theme.suggestionMuted, size: 8)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.darkTile))
            Spacer(minLength: 44)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Asistent razmišlja")
    }

    /// Poruka dok se izgovara: isto mesto i oblik kao poslata, samo bleđa dok nije poslata.
    private var spokenBubble: some View {
        HStack {
            Spacer(minLength: 44)
            Text(spoken)
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.peach))
                .opacity(0.7)
        }
        .accessibilityLabel("Izgovoreno, još nije poslato: " + spoken)
    }

    private var intro: some View {
        HStack(spacing: 8) {
            chip("Kako stojim danas?")
            chip("Šta da jedem sledeće?")
        }
    }

    private func chip(_ text: String) -> some View {
        Button {
            speech.stop()
            speech.reset()
            send(text)
        } label: {
            Text(text)
                .font(.system(size: 14, weight: .semibold))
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
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityLabel("Poslata slika")
                    }
                    if !item.text.isEmpty {
                        Text(item.text)
                            .font(.system(size: 15))
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.peach))
            }
        case .assistant:
            HStack {
                RevealText(text: item.text, color: Theme.ground, animate: !item.revealed) {
                    store.markRevealed(item.id)
                }
                .font(.system(size: 15))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.darkTile))
                Spacer(minLength: 44)
            }
        case .action:
            SwipeRow(
                trailing: item.undo == nil ? nil : SwipeAction(symbol: "arrow.uturn.backward", label: "Poništi", tint: Theme.butter) {
                    store.undo(item, context: context)
                },
                cornerRadius: 20
            ) {
                HStack(spacing: 10) {
                    Image(systemName: item.undone ? "arrow.uturn.backward.circle" : item.symbol)
                        .font(.system(size: 20, weight: .semibold))
                    Text(item.text)
                        .font(.system(size: 15, weight: .bold))
                        .strikethrough(item.undone)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if item.undo != nil {
                        Button {
                            swipeLock.tap { store.undo(item, context: context) }
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 15, weight: .bold))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Poništi")
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.leading, 12)
                .padding(.trailing, 6)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(item.undone ? Theme.navIdle : Theme.sage))
            }
        case .problem:
            Text(item.text)
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.butter))
        }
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
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Spacer(minLength: 0)
            Button {
                attachment = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ukloni sliku")
        }
        .padding(.leading, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.darkTile))
        .padding(.horizontal, 18)
        .padding(.bottom, 8)
    }

    /// Kratka poruka o glasu. Kad fali dozvola, dodir vodi pravo u podešavanja aplikacije.
    private func speechNotice(_ problem: String) -> some View {
        Button {
            if speech.needsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text(problem)
                    .font(.system(size: 14, weight: .semibold))
                    .multilineTextAlignment(.leading)
                if speech.needsSettings {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13, weight: .semibold))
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
        .padding(.horizontal, 18)
        .padding(.bottom, 8)
        .accessibilityLabel(speech.needsSettings ? problem + ". Otvori podešavanja." : problem)
    }

    // MARK: Traka

    /// Dugmad stoje gde i dugmad donje trake: ista ivica, ista visina, narandžasto desno.
    /// Između je talas glasa ili polje za kucanje.
    private var bar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            HStack(spacing: 4) {
                roundButton(symbol: "xmark", label: "Zatvori asistenta") {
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
                            Label("Slikaj", systemImage: "camera")
                        }
                        Button {
                            showPicker = true
                        } label: {
                            Label("Izaberi sliku", systemImage: "photo")
                        }
                    } label: {
                        roundLabel(symbol: "plus")
                    }
                    .accessibilityLabel("Dodaj sliku")
                } else {
                    roundButton(symbol: "keyboard", label: "Pređi na kucanje") {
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
                    .font(.system(size: 16))
                    .focused($focused)
                    .tint(Theme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.darkTile))
                    .padding(.bottom, 4)
                    .accessibilityLabel("Poruka")
            } else {
                VoiceWave(level: speech.level, active: listening)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(listening ? "Slušam" : "Mikrofon je isključen")
            }

            Button {
                mainAction()
            } label: {
                Image(systemName: mainSymbol)
                    .font(.system(size: 21, weight: .semibold))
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
            .disabled(store.isBusy)
            .opacity(store.isBusy ? 0.5 : 1)
            .accessibilityLabel(mainLabel)
        }
        .padding(.horizontal, 18)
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
        if mainSymbol == "arrow.up" { return "Pošalji" }
        return listening ? "Prekini slušanje" : "Govori"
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
        let snapshot = AssistantContext.snapshot(health: health, meals: meals, logs: logs, busy: calendar.busyLine)
        Task {
            await store.send(text: clean, image: image, snapshot: snapshot, context: context, navigate: navigate)
        }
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
            .font(.system(size: 16, weight: .semibold))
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
