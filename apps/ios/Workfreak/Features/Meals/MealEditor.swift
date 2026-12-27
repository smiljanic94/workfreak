import SwiftData
import SwiftUI

/// Pregled i izmena jednog obroka: posle slike, pri ručnom unosu ili kad se menja postojeći.
/// Polja važe za jednu porciju; porcija ih množi tek pri čuvanju.
struct MealEditor: View {
    let request: EditorRequest

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    enum Phase: Equatable {
        case ready
        case estimating
        case failed(String)
    }

    enum Field: Hashable {
        case name, kcal, protein, carbs, fat, quantity
    }

    @State private var name = ""
    @State private var kcal = 0
    @State private var protein = 0
    @State private var carbs = 0
    @State private var fat = 0
    @State private var portion = 1.0
    @State private var items: [MealEstimate.Item] = []
    @State private var note = ""
    @State private var product: FoodProduct?
    /// Pojedena količina proizvoda, u gramima ili mililitrima.
    @State private var quantity = 100
    @State private var phase: Phase = .ready
    @State private var prepared = false
    /// Vreme obroka koji se menja.
    @State private var moment: Date?
    @State private var preparation: Task<Void, Never>?
    @FocusState private var focus: Field?

    private var photo: UIImage? {
        if case .photo(let image) = request.mode { return image }
        return nil
    }

    private var barcode: String? {
        if case .barcode(let code) = request.mode { return code }
        return nil
    }

    private var existing: Meal? {
        if case .edit(let meal) = request.mode { return meal }
        return nil
    }

    private var title: String {
        switch request.mode {
        case .manual: return L("Ručni unos")
        case .photo: return L("Obrok sa slike")
        case .barcode: return L("Proizvod")
        case .edit: return L("Izmena obroka")
        }
    }

    private func scaled(_ value: Int) -> Int {
        Int((Double(value) * portion).rounded())
    }

    private var canSave: Bool {
        phase != .estimating && kcal > 0 && !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let photo {
                        photoCard(photo)
                    }
                    if barcode != nil, phase == .estimating {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(L("Tražim proizvod…"))
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                    }
                    if case .failed(let message) = phase {
                        failure(message)
                    }
                    nameAndEnergy
                    if let product { quantityRow(product) } else { portionRow }
                    macros
                    if !items.isEmpty {
                        itemList
                    }
                    if !note.isEmpty {
                        Text(note)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 4)
                    }
                    if existing != nil {
                        Button(role: .destructive) {
                            deleteMeal()
                        } label: {
                            Label(L("Obriši obrok"), systemImage: "trash")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Otkaži")) {
                        preparation?.cancel()
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Gotovo")) { focus = nil }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        }
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
        .task {
            guard !prepared else { return }
            prepared = true
            // Poseban Task: dok se birač slika zatvara, telefon prekida `.task` ovog lista, a s njim i slanje slike.
            preparation = Task { await prepare() }
        }
    }

    // MARK: Delovi

    private func photoCard(_ image: UIImage) -> some View {
        Color.clear
            .frame(height: 170)
            .frame(maxWidth: .infinity)
            .background {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                if phase == .estimating {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(L("Procenjujem obrok…"))
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.card))
                }
            }
            .accessibilityLabel(L("Slika obroka"))
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(message)
                .font(.system(size: 14))
            if photo != nil || barcode != nil {
                Button {
                    preparation = Task { await prepare() }
                } label: {
                    Text(L("Pokušaj ponovo"))
                        .font(.system(size: 14, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Theme.card))
                }
                .buttonStyle(.plain)
            }
            Text(L("Možeš i da uneseš ručno u polja ispod."))
                .font(.system(size: 13))
                .foregroundStyle(Theme.peachInk)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.butter))
    }

    private var nameAndEnergy: some View {
        VStack(alignment: .leading, spacing: 10) {
            fieldLabel(L("Naziv"))
            TextField(L("Na primer: piletina, pirinač i salata"), text: $name)
                .font(.system(size: 17, weight: .semibold))
                .focused($focus, equals: .name)
                .submitLabel(.done)
                .onSubmit { focus = nil }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.ground))

            fieldLabel(product == nil ? L("Kalorije po porciji") : L("Kalorije"))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", value: $kcal, format: .number.grouping(.never))
                    .font(.system(size: 34, weight: .heavy))
                    .keyboardType(.numberPad)
                    .focused($focus, equals: .kcal)
                    .frame(maxWidth: 130)
                Text("kcal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 60)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.ground))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    private var portionRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                fieldLabel(L("Porcija"))
                Text("× " + Fmt.number(portion, digits: portion == portion.rounded() ? 0 : 2))
                    .font(.system(size: 20, weight: .heavy))
            }
            Spacer(minLength: 8)
            stepButton(symbol: "minus", label: L("Manja porcija")) {
                portion = max(0.25, portion - 0.25)
            }
            stepButton(symbol: "plus", label: L("Veća porcija")) {
                portion = min(4, portion + 0.25)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(minHeight: 64)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    private func quantityRow(_ product: FoodProduct) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                fieldLabel(L("Količina"))
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    TextField("0", value: $quantity, format: .number.grouping(.never))
                        .font(.system(size: 20, weight: .heavy))
                        .monospacedDigit()
                        .keyboardType(.numberPad)
                        .focused($focus, equals: .quantity)
                        .frame(width: 58)
                    Text(product.unit)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 8)
            stepButton(symbol: "minus", label: L("Manja količina")) { quantity = max(5, quantity - 5) }
                .buttonRepeatBehavior(.enabled)
            stepButton(symbol: "plus", label: L("Veća količina")) { quantity = min(2000, quantity + 5) }
                .buttonRepeatBehavior(.enabled)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(minHeight: 64)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
        .onChange(of: quantity) { _, value in fill(product, min(2000, max(0, value))) }
    }

    private func stepButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.ground))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var macros: some View {
        HStack(spacing: 8) {
            macroField(L("Proteini"), value: $protein, field: .protein, tint: Theme.sky)
            macroField(L("Ugljeni h."), value: $carbs, field: .carbs, tint: Theme.butter)
            macroField(L("Masti"), value: $fat, field: .fat, tint: Theme.sage)
        }
    }

    private func macroField(_ label: String, value: Binding<Int>, field: Field, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.peachInk)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField("0", value: value, format: .number.grouping(.never))
                    .font(.system(size: 22, weight: .heavy))
                    .keyboardType(.numberPad)
                    .focused($focus, equals: field)
                Text("g")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.peachInk)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(tint))
    }

    private var itemList: some View {
        VStack(alignment: .leading, spacing: 0) {
            fieldLabel(L("Na slici"))
                .padding(.bottom, 6)
            ForEach(items) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(1)
                        Text("\(item.grams) g")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Text("\(item.kcal) kcal")
                        .font(.system(size: 14, weight: .bold))
                    Button {
                        remove(item)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Ukloni: \(item.name)"))
                }
                .frame(minHeight: 48)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    private var saveBar: some View {
        Button {
            save()
        } label: {
            Text(canSave ? L("Sačuvaj ") + Fmt.number(scaled(kcal)) + " kcal" : L("Sačuvaj"))
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.ground)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Capsule().fill(Theme.ink))
                .opacity(canSave ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!canSave)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Theme.ground)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.muted)
    }

    // MARK: Radnje

    private func prepare() async {
        switch request.mode {
        case .manual:
            focus = .name
        case .edit(let meal):
            moment = meal.date
            name = meal.name
            kcal = meal.kcal
            protein = meal.protein
            carbs = meal.carbs
            fat = meal.fat
        case .photo:
            await estimate()
        case .barcode(let code):
            await look(up: code)
        }
    }

    private func estimate() async {
        guard let photo else { return }
        phase = .estimating
        let before = [kcal, protein, carbs, fat]
        do {
            let result = try await ClaudeClient.estimateMeal(from: photo)
            if result.items.isEmpty {
                note = ""
                phase = .failed(result.note.isEmpty ? L("Na slici nisam prepoznao hranu.") : result.note)
                return
            }
            // Ono što je korisnik otkucao dok je čekao je tačnije od procene i ostaje.
            if name.trimmingCharacters(in: .whitespaces).isEmpty, focus != .name {
                name = result.name
            }
            note = result.note
            let typingNumber = focus != nil && focus != .name
            if before == [kcal, protein, carbs, fat], !typingNumber {
                items = result.items
                recalculateFromItems()
            } else {
                // Sastojci bi pri uklanjanju oduzimali od korisnikovih brojeva, pa se uz njih ne prikazuju.
                items = []
            }
            phase = .ready
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func look(up code: String) async {
        phase = .estimating
        do {
            let found = try await FoodLookup.product(code)
            // Ono što je korisnik otkucao dok je čekao ostaje.
            if name.trimmingCharacters(in: .whitespaces).isEmpty { name = found.name }
            phase = .ready
            guard kcal == 0 else { return }
            product = found
            // Porcija nestaje sa ekrana, a važi količina.
            portion = 1
            quantity = found.serving ?? 100
            fill(found, quantity)
            note = L("Podaci: \(FoodProduct.source), \(Fmt.number(found.kcal)) kcal na 100 \(found.unit). Unose ih korisnici, pa ih uporedi sa pakovanjem.")
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(error.localizedDescription)
        }
    }

    private func fill(_ product: FoodProduct, _ quantity: Int) {
        let eaten = product.amount(quantity)
        kcal = eaten.kcal
        protein = eaten.protein
        carbs = eaten.carbs
        fat = eaten.fat
    }

    private func recalculateFromItems() {
        kcal = items.reduce(0) { $0 + $1.kcal }
        protein = items.reduce(0) { $0 + $1.protein }
        carbs = items.reduce(0) { $0 + $1.carbs }
        fat = items.reduce(0) { $0 + $1.fat }
    }

    /// Uklanja sastojak i oduzima njegove vrednosti, da ručne izmene ostalih polja ostanu.
    private func remove(_ item: MealEstimate.Item) {
        items.removeAll { $0.id == item.id }
        kcal = max(0, kcal - item.kcal)
        protein = max(0, protein - item.protein)
        carbs = max(0, carbs - item.carbs)
        fat = max(0, fat - item.fat)
    }

    private func save() {
        Haptics.success()
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // Agent sa računara je obrok možda obrisao dok je izmena bila otvorena; tada se upisuje kao nov.
        if let meal = existing, meal.modelContext != nil, !meal.isDeleted {
            meal.name = cleanName
            meal.kcal = scaled(kcal)
            meal.protein = scaled(protein)
            meal.carbs = scaled(carbs)
            meal.fat = scaled(fat)
        } else {
            context.insert(
                Meal(
                    date: moment ?? .now,
                    name: cleanName,
                    kcal: scaled(kcal),
                    protein: scaled(protein),
                    carbs: scaled(carbs),
                    fat: scaled(fat),
                    fromPhoto: photo != nil
                )
            )
        }
        try? context.save()
        dismiss()
    }

    private func deleteMeal() {
        Haptics.warning()
        if let meal = existing, meal.modelContext != nil, !meal.isDeleted {
            context.delete(meal)
            try? context.save()
        }
        dismiss()
    }
}
