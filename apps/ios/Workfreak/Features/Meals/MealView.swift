import PhotosUI
import SwiftData
import SwiftUI

/// Šta uređivač obroka treba da otvori.
struct EditorRequest: Identifiable {
    enum Mode {
        case manual
        case photo(UIImage)
        case edit(Meal)
    }

    let id = UUID()
    let mode: Mode
    /// Dan ishrane za koji se upisuje nov obrok; `nil` je današnji.
    var day: Date?
}

/// Obrok koji je upravo obrisan, dok još može da se vrati.
struct DeletedMeal {
    let id = UUID()
    let date: Date
    let name: String
    let kcal: Int
    let protein: Int
    let carbs: Int
    let fat: Int
    let fromPhoto: Bool
}

/// Stranica Obrok: zbir dana, šta je uneto, ponavljanje i novi unos. Menja se današnji dan i sedam pre njega.
struct MealView: View {
    /// Brza radnja sa donje trake: slikaj, galerija ili ručni unos.
    var quick: QuickRequest?
    /// Menja se kad vidžet odvede na drugo mesto: kamera i galerija se tada zatvaraju.
    var left = 0

    @Environment(\.modelContext) private var context
    /// Poslednjih 160 obroka: dovoljno za osam dana koji se menjaju i za predloge za ponavljanje.
    @Query(MealView.latest) private var meals: [Meal]

    // Čitaju se da se stranica osveži kad se plan promeni u Nalogu.
    @AppStorage("plan.kcal") private var planKcal = Plan.Defaults.kcal
    @AppStorage("plan.protein") private var planProtein = Plan.Defaults.protein

    // Menja se sa vezom i pristankom, da se slikanje pojavi čim asistent proradi.
    @AppStorage(KeychainStore.changeKey) private var linkVersion = 0

    @State private var editor: EditorRequest?
    /// Raniji dan koji se gleda i menja; `nil` je današnji.
    @State private var picked: Date?
    @State private var showCamera = false
    @State private var showPicker = false
    @State private var pendingImage: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var cameraMissing = false
    @State private var deleted: DeletedMeal?
    @Environment(SwipeLock.self) private var swipeLock

    static var latest: FetchDescriptor<Meal> {
        var descriptor = FetchDescriptor<Meal>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 160
        return descriptor
    }

    private var today: Date { FoodDay.start(of: .now) }
    private var day: Date { PastDays.day(picked, today: today) }
    private var isToday: Bool { day == today }
    /// Obroci dana koji se gleda.
    private var shown: [Meal] { meals.eaten(on: day) }

    /// Dan za nov upis. Današnji ostaje prazan, da se vreme uzme u trenutku čuvanja.
    private var target: Date? { isToday ? nil : day }

    /// Procena sa slike radi samo uz asistenta. Bez njega se obrok upisuje ručno.
    private var canEstimate: Bool {
        _ = linkVersion
        return AssistantLink.isReady
    }

    private var filledDays: Set<Date> {
        let from = PastDays.days(to: today).first ?? today
        return Set(meals.lazy.map { FoodDay.start(of: $0.date) }.filter { $0 >= from })
    }

    /// Poslednji različiti obroci, da se isti ne kuca dvaput.
    private var repeats: [Meal] {
        var seen = Set<String>()
        var result: [Meal] = []
        for meal in meals {
            let key = meal.name.lowercased()
            if seen.insert(key).inserted {
                result.append(meal)
            }
            if result.count == 4 { break }
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                DayStrip(today: today, picked: $picked, filled: filledDays)
                summary
                daySection
                if !repeats.isEmpty {
                    repeatSection
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .underFloatingHeader()
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .backToToday($picked)
        .sheet(item: $editor) { request in
            MealEditor(request: request)
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: openPendingImage) {
            CameraPicker { image in
                pendingImage = image
                showCamera = false
            }
            .ignoresSafeArea()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    editor = EditorRequest(mode: .photo(image), day: target)
                }
                pickerItem = nil
            }
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: left) { _, _ in
            showCamera = false
            showPicker = false
        }
        .onChange(of: quick) { _, request in
            guard let request else { return }
            // Brza radnja sa trake i vidžeta uvek upisuje u današnji dan.
            picked = nil
            Task {
                // Stranica prvo doklizi, pa se otvara unos.
                try? await Task.sleep(for: .milliseconds(250))
                switch request.action {
                case .mealCamera:
                    // Započet unos se ne gubi: ostaje otvoren umesto kamere.
                    guard editor == nil else { return }
                    guard canEstimate else {
                        editor = EditorRequest(mode: .manual)
                        return
                    }
                    if showPicker {
                        showPicker = false
                        try? await Task.sleep(for: .milliseconds(600))
                    }
                    if CameraPicker.isAvailable {
                        showCamera = true
                    } else {
                        cameraMissing = true
                    }
                case .mealGallery:
                    showPicker = true
                case .mealManual:
                    editor = EditorRequest(mode: .manual)
                default:
                    break
                }
            }
        }
        .alert(L("Kamera nije dostupna"), isPresented: $cameraMissing) {
            Button(L("U redu"), role: .cancel) {}
        } message: {
            Text(L("Na ovom uređaju nema kamere. Izaberi sliku iz galerije ili unesi ručno."))
        }
    }

    private func openPendingImage() {
        guard let image = pendingImage else { return }
        pendingImage = nil
        // Kamera se još zatvara; list sa procenom se otvara tek kad se ona skloni, inače ga telefon ne prikaže.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            editor = EditorRequest(mode: .photo(image), day: target)
        }
    }

    // MARK: Zbir dana

    private var summary: some View {
        let eaten = shown.totalKcal
        let left = planKcal - eaten
        let progress = min(1, Double(eaten) / Double(planKcal))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(Fmt.number(eaten))
                    .font(.system(size: 44, weight: .heavy))
                    .contentTransition(.numericText())
                Text("/ " + Fmt.number(planKcal))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.peachInk)
                Spacer(minLength: 8)
                Text(left >= 0 ? L("ostaje ") + Fmt.number(left) : L("preko za ") + Fmt.number(-left))
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("Uneto \(eaten) od \(planKcal) kcal."))

            Capsule()
                .fill(Theme.peachSoft)
                .frame(height: 10)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.ink)
                            .frame(width: eaten == 0 ? 0 : max(10, geo.size.width * progress))
                    }
                }
                .accessibilityHidden(true)

            HStack(spacing: 6) {
                macro(L("Proteini"), value: shown.totalProtein, goal: planProtein)
                macro(L("Ugljeni h."), value: shown.totalCarbs, goal: nil)
                macro(L("Masti"), value: shown.totalFat, goal: nil)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.peach).shadow(color: Theme.peachShadow, radius: 13, y: 10))
        // Zbir i traka napretka prelaze na novu vrednost, ne skaču.
        .animation(.snappy(duration: 0.35), value: eaten)
    }

    private func macro(_ label: String, value: Int, goal: Int?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.peachInk)
            Text(goal.map { "\(value) / \($0) g" } ?? "\(value) g")
                .font(.system(size: 14, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.peachSoft))
        .accessibilityElement(children: .combine)
    }

    // MARK: Uneto

    private var emptyText: String {
        guard isToday else { return L("Za ovaj dan ništa nije upisano.") }
        return canEstimate ? L("Još ništa. Slikaj tanjir ili unesi ručno.") : L("Još ništa. Unesi ručno.")
    }

    private var daySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(isToday ? L("Uneto danas") : L("Uneto: \(PastDays.name(day))"))
            if shown.isEmpty {
                Text(emptyText)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
            } else {
                ForEach(shown) { meal in
                  SwipeRow(
                    leading: SwipeAction(symbol: "plus", label: L("Ponovi obrok"), tint: Theme.sage) { repeatMeal(meal) },
                    trailing: SwipeAction(symbol: "trash", label: L("Obriši obrok"), tint: Theme.peach) { remove(meal) }
                  ) {
                    Button {
                        swipeLock.tap { editor = EditorRequest(mode: .edit(meal)) }
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(meal.name)
                                    .font(.system(size: 16, weight: .bold))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(L("P \(meal.protein) g · UH \(meal.carbs) g · M \(meal.fat) g"))
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 0) {
                                Text(Fmt.number(meal.kcal))
                                    .font(.system(size: 20, weight: .heavy))
                                Text("kcal")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Theme.muted)
                            }
                            Image(systemName: "pencil")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("\(meal.name), \(meal.kcal) kcal. Izmeni."))
                  }
                }
            }
        }
    }

    // MARK: Ponovi obrok

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(L("Ponovi obrok"))
            ForEach(repeats) { meal in
                HStack(spacing: 12) {
                    Text(meal.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(Fmt.number(meal.kcal) + " kcal")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    Button {
                        repeatMeal(meal)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Theme.sage))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Dodaj ponovo: \(meal.name)"))
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
            }
        }
    }

    private func repeatMeal(_ meal: Meal) {
        Haptics.success()
        let copy = Meal(
            date: FoodDay.moment(on: day),
            name: meal.name,
            kcal: meal.kcal,
            protein: meal.protein,
            carbs: meal.carbs,
            fat: meal.fat,
            fromPhoto: false
        )
        withAnimation(.snappy(duration: 0.25)) {
            context.insert(copy)
        }
    }

    /// Brisanje ostavlja pet sekundi da se vrati.
    private func remove(_ meal: Meal) {
        Haptics.warning()
        let copy = DeletedMeal(date: meal.date, name: meal.name, kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat, fromPhoto: meal.fromPhoto)
        withAnimation(.snappy(duration: 0.25)) {
            context.delete(meal)
            deleted = copy
        }
        try? context.save()
        Task {
            try? await Task.sleep(for: .seconds(5))
            if deleted?.id == copy.id {
                withAnimation(.snappy(duration: 0.25)) { deleted = nil }
            }
        }
    }

    private func restore() {
        Haptics.tap()
        guard let item = deleted else { return }
        withAnimation(.snappy(duration: 0.25)) {
            context.insert(Meal(date: item.date, name: item.name, kcal: item.kcal, protein: item.protein, carbs: item.carbs, fat: item.fat, fromPhoto: item.fromPhoto))
            deleted = nil
        }
        try? context.save()
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Novi unos

    private var actions: some View {
      VStack(spacing: 8) {
        if let deleted {
            HStack(spacing: 10) {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .bold))
                Text(deleted.name)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(L("Poništi")) { restore() }
                    .font(.system(size: 14, weight: .heavy))
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
            }
            .foregroundStyle(Theme.ground)
            .padding(.horizontal, 16)
            .background(Capsule().fill(Theme.darkTile))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        if canEstimate {
            HStack(spacing: 8) {
                Button {
                    if CameraPicker.isAvailable {
                        showCamera = true
                    } else {
                        cameraMissing = true
                    }
                } label: {
                    mainAction(L("Slikaj"), symbol: "camera.fill")
                }
                .buttonStyle(.plain)

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    roundAction(symbol: "photo")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Izaberi sliku iz galerije"))

                Button {
                    editor = EditorRequest(mode: .manual, day: target)
                } label: {
                    roundAction(symbol: "pencil")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Unesi ručno"))
            }
        } else {
            Button {
                editor = EditorRequest(mode: .manual, day: target)
            } label: {
                mainAction(L("Unesi ručno"), symbol: "pencil")
            }
            .buttonStyle(.plain)
        }
      }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .background(
            LinearGradient(
                colors: [Theme.ground.opacity(0), Theme.ground, Theme.ground],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func mainAction(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Theme.ground)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(Theme.ink))
    }

    private func roundAction(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: 52, height: 52)
            .background(Circle().fill(Theme.card))
    }
}
