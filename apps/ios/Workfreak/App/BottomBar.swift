import SwiftUI

/// Brza radnja stranice: nudi se kad se ikonica stranice u donjoj traci zadrži.
enum QuickAction: String, Identifiable {
    case weight
    case mealCamera
    case mealGallery
    case mealManual
    case trainingSet

    var id: String { rawValue }

    var page: Page {
        switch self {
        case .weight: return .today
        case .mealCamera, .mealGallery, .mealManual: return .meal
        case .trainingSet: return .training
        }
    }

    var symbol: String {
        switch self {
        case .weight: return "scalemass"
        case .mealCamera: return "camera.fill"
        case .mealGallery: return "photo"
        case .mealManual: return "pencil"
        case .trainingSet: return "checkmark"
        }
    }

    var title: String {
        switch self {
        case .weight: return "Težina"
        case .mealCamera: return "Slikaj"
        case .mealGallery: return "Galerija"
        case .mealManual: return "Ručno"
        case .trainingSet: return "Serija"
        }
    }
}

extension Page {
    /// Od najčešće ka ređim. Raspored nema brz unos: kalendar se samo čita.
    var quickActions: [QuickAction] {
        switch self {
        case .today: return [.weight]
        case .schedule: return []
        case .meal: return [.mealCamera, .mealGallery, .mealManual]
        case .training: return [.trainingSet]
        }
    }
}

/// Zahtev stranici da odmah otvori unos. Svaki zahtev je nov, pa ista radnja može i dvaput zaredom.
struct QuickRequest: Equatable {
    let id = UUID()
    let action: QuickAction
}

/// Traka na dnu: četiri stranice levo, narandžasto AI dugme uvek desno.
///
/// - Dodir na ikonicu otvara stranicu. Držanje iznad nje razvija brze radnje te stranice, samo kao ikonice:
///   prst klizne do radnje i pusti se, ili se pusti pa se radnja dodirne.
/// - Dodir na AI dugme razvija načine za asistenta, zdesna ulevo. Držanje odmah uključuje glas.
/// - Potez nagore bilo gde na traci otvara razgovor.
struct BottomBar: View {
    static let space = "bottomBar"

    @Binding var page: Page
    /// Dok je asistent otvoren, stranice u traci nestaju. Narandžasto dugme ostaje na mestu
    /// dok ga isto takvo dugme razgovora ne preuzme, pa se pri otvaranju ne vidi nikakav skok.
    var assistantOpen = false
    var onAssistant: (AssistantStart) -> Void
    var onQuick: (QuickAction) -> Void

    @State private var options = false
    @State private var handedOver = false
    /// Sa kojim načinom je asistent poslednji put otvoren; po tome dugme zna u šta da se pretopi.
    @State private var lastStart: AssistantStart = .idle
    /// Stranica čije su brze radnje razvijene.
    @State private var menu: Page?
    /// Stavka iznad koje je prst.
    @State private var hover: String?
    @State private var frames: [String: CGRect] = [:]
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 4) {
            if options {
                Spacer(minLength: 0)
                option("photo", "Pošalji sliku asistentu", .gallery)
                option("camera.fill", "Slikaj za asistenta", .camera)
                option("keyboard", "Kucaj asistentu", .typing)
                option("mic.fill", "Govori asistentu", .voice)
            } else {
                ForEach(Page.allCases) { item in
                    navIcon(item)
                }
                Spacer(minLength: 0)
            }
            aiButton
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        // Prazan deo trake: potez nagore otvara razgovor.
        .background {
            Color.clear
                .contentShape(Rectangle())
                .modifier(BarPress(onTap: { closeMenu() }, onSwipeUp: { open(.idle) }))
        }
        // Dodir bilo gde iznad trake zatvara brze radnje. Sidro bez veličine stoji na gornjoj ivici trake,
        // a ono što se na njega okači donjom ivicom raste nagore, preko stranice.
        .overlay(alignment: .top) {
            Color.clear
                .frame(width: 0, height: 0)
                .overlay(alignment: .bottom) {
                    if menu != nil {
                        Color.black.opacity(0.001)
                            .frame(width: 3000, height: 3000)
                            .onTapGesture { closeMenu() }
                            .accessibilityLabel("Zatvori brze radnje")
                            .accessibilityAddTraits(.isButton)
                    }
                }
        }
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(width: 0, height: 0)
                .overlay(alignment: .bottomLeading) {
                    if let item = menu {
                        // Meni stoji iznad trake, poravnat sa ikonicom iz koje je izrastao.
                        quickMenu(item)
                            .fixedSize()
                            .offset(x: 16 + CGFloat(Page.allCases.firstIndex(of: item) ?? 0) * 48, y: -12)
                    }
                }
        }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(QuickFramesKey.self) { frames = $0 }
        .animation(.snappy(duration: 0.25), value: options)
        .animation(.snappy(duration: 0.3), value: page)
        .animation(.spring(duration: 0.3, bounce: 0.25), value: menu)
        .animation(.snappy(duration: 0.15), value: hover)
        .sensoryFeedback(.impact, trigger: options)
        .onChange(of: page) { _, _ in closeMenu() }
        .task(id: assistantOpen) {
            var instant = Transaction()
            instant.disablesAnimations = true
            if assistantOpen {
                // Dugme razgovora se za to vreme pojavi ispod ovog, na istom mestu.
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                withTransaction(instant) { handedOver = true }
            } else {
                withTransaction(instant) { handedOver = false }
            }
        }
    }

    // MARK: Stranice

    private func navIcon(_ item: Page) -> some View {
        Image(systemName: item.symbol)
            .font(.system(size: 18, weight: .semibold))
            .frame(width: 44, height: 44)
            .foregroundStyle(page == item ? Theme.ink : (menu == item ? Theme.ground : Theme.navIdle))
            .background {
                // Jedan krug klizi sa stranice na stranicu.
                if page == item {
                    Circle()
                        .fill(Theme.ground)
                        .matchedGeometryEffect(id: "selected", in: selection)
                } else if menu == item {
                    Circle().fill(Theme.darkTile)
                }
            }
            // Ikonica se podigne dok su njene radnje razvijene.
            .scaleEffect(menu == item ? 1.14 : 1)
            .contentShape(Circle())
            .modifier(
                BarPress(
                    onTap: {
                        closeMenu()
                        go(item)
                    },
                    onHold: { openMenu(item) },
                    onMove: { location in track(location, on: item) },
                    onRelease: { release(on: item) },
                    onSwipeUp: { open(.idle) }
                )
            )
            .opacity(assistantOpen ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(page == item ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { go(item) }
            .accessibilityActions {
                ForEach(item.quickActions) { action in
                    Button(action.title) { onQuick(action) }
                }
            }
    }

    private func go(_ item: Page) {
        withAnimation(.snappy(duration: 0.3)) { page = item }
    }

    // MARK: Brze radnje

    private struct Entry: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let action: QuickAction?
    }

    /// Odozgo nadole: prvo sama stranica, pa radnje; najčešća je na dnu, najbliža prstu.
    private func entries(_ item: Page) -> [Entry] {
        [Entry(id: "page", symbol: item.symbol, title: item.title, action: nil)]
            + item.quickActions.reversed().map { Entry(id: $0.id, symbol: $0.symbol, title: $0.title, action: $0) }
    }

    private func quickMenu(_ item: Page) -> some View {
        VStack(spacing: 8) {
            ForEach(entries(item)) { entry in
                let active = hover == entry.id
                Button {
                    run(entry, on: item)
                } label: {
                    // Samo ikonica; ime stavke čita VoiceOver.
                    Image(systemName: entry.symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(active ? Theme.accent : Theme.card))
                        .scaleEffect(active ? 1.16 : 1)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.title)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: QuickFramesKey.self, value: [entry.id: proxy.frame(in: .named(Self.space))])
                    }
                }
            }
        }
        .shadow(color: Color.black.opacity(0.28), radius: 16, y: 8)
        .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
        .accessibilityAddTraits(.isModal)
    }

    private func openMenu(_ item: Page) {
        options = false
        hover = nil
        menu = item
        Haptics.press()
    }

    private func closeMenu() {
        guard menu != nil else { return }
        menu = nil
        hover = nil
    }

    /// Prst klizi posle držanja: označava se stavka iznad koje je.
    private func track(_ point: CGPoint, on item: Page) {
        guard menu == item else { return }
        let found = entries(item).first { entry in
            guard let frame = frames[entry.id] else { return false }
            return frame.insetBy(dx: -40, dy: -4).contains(point)
        }?.id
        if found != hover {
            hover = found
            if found != nil { Haptics.select() }
        }
    }

    /// Prst je pušten: iznad stavke je izvršava, inače meni ostaje otvoren za dodir.
    private func release(on item: Page) {
        guard menu == item, let id = hover, let entry = entries(item).first(where: { $0.id == id }) else { return }
        run(entry, on: item)
    }

    private func run(_ entry: Entry, on item: Page) {
        closeMenu()
        if let action = entry.action {
            onQuick(action)
        } else {
            go(item)
        }
    }

    // MARK: AI dugme

    private var aiSymbol: String {
        if assistantOpen {
            // Pretapa se u ono što dugme razgovora pokazuje u trenutku kad ga preuzme.
            return lastStart == .voice ? "stop.fill" : "mic.fill"
        }
        return options ? "xmark" : "sparkles"
    }

    private var aiButton: some View {
        Image(systemName: aiSymbol)
            .font(.system(size: 21, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(Theme.ink)
            .frame(width: 52, height: 52)
            .background(Circle().fill(Theme.accent))
            .opacity(handedOver ? 0 : 1)
            .contentShape(Circle())
            .modifier(
                BarPress(
                    onTap: {
                        closeMenu()
                        options.toggle()
                    },
                    onHold: { open(.voice) },
                    onSwipeUp: { open(.idle) }
                )
            )
            .accessibilityElement()
            .accessibilityLabel(options ? "Zatvori načine" : "Asistent")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { options.toggle() }
            .accessibilityAction(named: Text("Govori")) { open(.voice) }
            .accessibilityAction(named: Text("Otvori razgovor")) { open(.idle) }
    }

    private func open(_ start: AssistantStart) {
        closeMenu()
        options = false
        lastStart = start
        onAssistant(start)
    }

    private func option(_ symbol: String, _ label: String, _ start: AssistantStart) -> some View {
        Button {
            open(start)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Theme.ground))
                .padding(.trailing, 4)
        }
        .buttonStyle(.plain)
        .transition(.move(edge: .trailing).combined(with: .opacity))
        .accessibilityLabel(label)
    }
}

/// Gde su stavke brzih radnji, u prostoru trake; po tome se zna iznad koje je prst.
private struct QuickFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Jedan potez za dugmad u traci, da se dodir, držanje i prevlačenje ne otimaju jedan drugom:
/// kratak dodir, držanje (posle 0,35 s), klizanje prsta posle držanja i potez nagore.
struct BarPress: ViewModifier {
    var onTap: () -> Void
    var onHold: (() -> Void)?
    /// Položaj prsta posle držanja, u prostoru trake.
    var onMove: ((CGPoint) -> Void)?
    /// Prst je pušten posle držanja.
    var onRelease: (() -> Void)?
    var onSwipeUp: () -> Void

    @State private var began = false
    @State private var held = false
    @State private var moved = false
    @State private var swiped = false
    @State private var timer: Task<Void, Never>?

    func body(content: Content) -> some View {
        content.gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(BottomBar.space))
                .onChanged { value in
                    if !began {
                        began = true
                        held = false
                        moved = false
                        swiped = false
                        if onHold != nil {
                            timer = Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(350))
                                guard !Task.isCancelled, began, !moved, !swiped else { return }
                                held = true
                                onHold?()
                            }
                        }
                    }
                    if held {
                        onMove?(value.location)
                        return
                    }
                    guard !swiped else { return }
                    let move = value.translation
                    if move.height < -28, abs(move.height) > abs(move.width) * 1.2 {
                        swiped = true
                        timer?.cancel()
                        onSwipeUp()
                    } else if abs(move.width) > 12 || abs(move.height) > 12 {
                        // Prst se pomerio: više nije ni dodir ni držanje.
                        moved = true
                        timer?.cancel()
                    }
                }
                .onEnded { _ in
                    timer?.cancel()
                    if held {
                        onRelease?()
                    } else if !moved && !swiped {
                        onTap()
                    }
                    began = false
                    held = false
                }
        )
    }
}
