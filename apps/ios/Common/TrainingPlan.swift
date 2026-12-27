import Foundation

/// Jedna vežba iz plana: šta se radi, sa čim, i čime može da se zameni.
struct Exercise {
    let key: String
    /// Ključ crteža u FigureData; "none" znači da crteža nema.
    let figure: String
    let prescription: String
    let alternatives: [String]
    /// Zahtevnost za ceo sistem: 3 složena vežba sa slobodnim teretom, 2 složena uz oslonac ili mašinu, 1 izolacija.
    let demand: Int

    // Naziv, teret, oprema, mišići i razlog su upisani na srpskom, a čitaju se na jeziku aplikacije.
    private let nameText: String
    private let loadText: String
    private let equipmentText: String
    private let musclesText: String
    private let whyText: String?
    /// Polazna kilaža vežbe koju je korisnik sam dodao; `nil` za vežbe iz plana.
    private let ownKg: Double?

    init(key: String, name: String, figure: String, prescription: String, load: String, equipment: String, alternatives: [String], demand: Int, muscles: String, why: String?, ownKg: Double? = nil) {
        self.key = key
        self.figure = figure
        self.prescription = prescription
        self.alternatives = alternatives
        self.demand = demand
        nameText = name
        loadText = load
        equipmentText = equipment
        musclesText = muscles
        whyText = why
        self.ownKg = ownKg
    }

    /// Korisnikova vežba: ime je njegovo, pa se ne prevodi, a kilaža se ne preračunava.
    var isOwn: Bool { ownKg != nil }
    var name: String { isOwn ? nameText : L(key: nameText) }
    /// „100 kg“ ostaje kako jeste; prevodi se samo „težina tela“.
    var load: String { L(key: loadText) }
    var equipment: String { L(key: equipmentText) }
    /// Mišići koje vežba najviše angažuje; svaki se prevodi zasebno.
    var muscles: String {
        musclesText.components(separatedBy: ", ").map { L(key: $0) }.joined(separator: ", ")
    }
    /// Zašto je prva zamena dobar izbor.
    var why: String? { whyText.map { L(key: $0) } }

    var demandName: String {
        switch demand {
        case 3: return L("visoka")
        case 2: return L("srednja")
        default: return L("niska")
        }
    }

    /// Kratko objašnjenje zahtevnosti, da se zna zašto vežba umara više ili manje.
    var demandNote: String {
        switch demand {
        case 3: return L("Radi ceo sistem: više zglobova, slobodan teret i core.")
        case 2: return L("Više mišića, ali uz oslonac ili mašinu.")
        default: return L("Izolacija: jedan zglob, malo umara ostatak tela.")
        }
    }

    /// Polazna kilaža iz plana; kod para bučica je to jedna bučica. Bez tereta je 0.
    var startKg: Double {
        if let ownKg { return ownKg }
        let number = (isPair ? String(loadText.drop { $0 != "×" }.dropFirst()) : loadText).filter { $0.isNumber }
        return Double(number) ?? 0
    }

    /// Teret su dve bučice: „2 × 16 kg“.
    var isPair: Bool { loadText.contains("×") }

    /// Radi se svojom težinom; kilaža je onda samo dodat teret.
    var isBodyweight: Bool { !loadText.contains("kg") }

    /// Najmanji korak kilaže na toj opremi: bučice po 2, mašina po 5, šipka i kabl po 2,5 kg.
    var kgStep: Double {
        if equipmentText.contains("bučic") { return 2 }
        return equipmentText.contains("mašina") ? 5 : 2.5
    }

    /// Najmanje što ta oprema može: prazna šipka je 20 kg, a za biceps postoje i kratke od 10.
    var leastKg: Double {
        if equipmentText.contains("bučic") { return 2 }
        if equipmentText.contains("šipk") { return demand == 1 ? 10 : 20 }
        return 5
    }

    /// Ponavljanja iz plana: „4 × 6–8“ je 6...8, a „6 × 20 m“ je 20...20.
    var repRange: ClosedRange<Int> {
        let numbers = repText.split { !$0.isNumber }.compactMap { Int($0) }
        let low = numbers.first ?? 10
        return low...max(low, numbers.last ?? low)
    }

    /// Jedinica umesto ponavljanja: „m“ ili „s“, prazno kad se broje ponavljanja.
    var repUnit: String {
        repText.hasSuffix(" m") ? "m" : (repText.hasSuffix(" s") ? "s" : "")
    }

    private var repText: String {
        prescription.components(separatedBy: "×").last?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    /// Kilaža kako se čita: „100 kg“, „2 × 16 kg“, „težina tela“ ili „+5 kg“ kad se težini tela doda teret.
    func loadLabel(_ kg: Double) -> String {
        let text = Fmt.kilos(kg)
        if isBodyweight {
            return kg > 0 ? "+\(text) kg" : load
        }
        return (isPair ? "2 × " : "") + "\(text) kg"
    }

    /// Broj serija: prvi broj u zapisu „4 × 5", najviše šest.
    var setCount: Int {
        let digits = prescription.prefix { $0.isNumber }
        return min(6, Int(digits) ?? 3)
    }
}

/// Šta se može raditi danas: tip treninga i vežbe koje idu uz njega.
struct TrainingType: Identifiable {
    let key: String
    let list: [String]
    /// Sastavio ga je korisnik.
    let isOwn: Bool
    private let nameText: String
    var id: String { key }
    /// Naziv iz plana je upisan na srpskom, a čita se na jeziku aplikacije. Korisnikov ostaje kakav jeste.
    var name: String { isOwn ? nameText : L(key: nameText) }

    init(key: String, name: String, list: [String], isOwn: Bool = false) {
        self.key = key
        self.list = list
        self.isOwn = isOwn
        nameText = name
    }
}

/// Vežbe i tipovi sa platna. Kilaže su polazne vrednosti iz plana.
enum TrainingPlan {
    /// Sve što može da se izabere: prvo ono što je korisnik sastavio, pa treninzi iz plana.
    static var types: [TrainingType] {
        TrainingBook.shared.own.workouts.map { TrainingType(key: $0.key, name: $0.name, list: $0.list, isOwn: true) } + builtIn
    }

    /// Trening po ključu. Obrisan ili nepoznat vodi na prvi iz plana.
    static func type(_ key: String) -> TrainingType {
        types.first { $0.key == key } ?? builtIn[0]
    }

    static let builtIn: [TrainingType] = [
        TrainingType(key: "donji", name: "Donji deo", list: ["cucanj", "rdl", "bugarski", "pregib", "listovi", "sanke"]),
        TrainingType(key: "gornji", name: "Gornji deo", list: ["klupa", "lat", "ohp", "veslanjeG", "biceps", "triceps"]),
        TrainingType(key: "celo", name: "Celo telo", list: ["cucanj", "klupa", "veslanjeS", "ohp", "rdl", "trbuh"]),
        TrainingType(key: "grudi", name: "Grudi", list: ["klupa", "kosi", "propadanja", "triceps", "trbuh"]),
        TrainingType(key: "ledja", name: "Leđa", list: ["lat", "veslanjeS", "veslanjeG", "face", "biceps"]),
        TrainingType(key: "ramena", name: "Ramena", list: ["ohp", "ramena", "lateral", "face", "trbuh"]),
        TrainingType(key: "ruke", name: "Ruke", list: ["biceps", "triceps", "cekic", "propadanja"]),
    ]

    static let pool: [String: Exercise] = {
        let all: [Exercise] = [
            Exercise(key: "cucanj", name: "Čučanj sa šipkom", figure: "squat", prescription: "4 × 5", load: "100 kg", equipment: "šipka i stalak", alternatives: ["prednji", "goblet", "presa"], demand: 3, muscles: "kvadriceps, gluteus, core, donja leđa", why: "Prednji čučanj: isti pokret, a manje opterećuje donja leđa pred mrtvo dizanje."),
            Exercise(key: "prednji", name: "Prednji čučanj", figure: "frontsquat", prescription: "4 × 8", load: "70 kg", equipment: "šipka i stalak", alternatives: [], demand: 3, muscles: "kvadriceps, gluteus, core, gornja leđa", why: nil),
            Exercise(key: "goblet", name: "Goblet čučanj", figure: "frontsquat", prescription: "4 × 12", load: "32 kg", equipment: "jedna bučica", alternatives: [], demand: 2, muscles: "kvadriceps, gluteus, core", why: nil),
            Exercise(key: "presa", name: "Nožna presa", figure: "none", prescription: "4 × 10", load: "180 kg", equipment: "mašina", alternatives: [], demand: 2, muscles: "kvadriceps, gluteus", why: nil),
            Exercise(key: "rdl", name: "Rumunsko mrtvo dizanje", figure: "rdl", prescription: "4 × 6–8", load: "90 kg", equipment: "šipka", alternatives: ["trap", "hip", "pregib"], demand: 3, muscles: "zadnja loža, gluteus, donja leđa, stisak", why: "Trap šipka: isti zadnji lanac, a lakši položaj za leđa."),
            Exercise(key: "trap", name: "Mrtvo dizanje, trap šipka", figure: "trapbar", prescription: "4 × 5", load: "120 kg", equipment: "trap šipka", alternatives: [], demand: 3, muscles: "noge, gluteus, leđa, stisak", why: nil),
            Exercise(key: "hip", name: "Hip thrust", figure: "hipthrust", prescription: "3 × 10", load: "100 kg", equipment: "šipka i klupa", alternatives: [], demand: 2, muscles: "gluteus, zadnja loža", why: nil),
            Exercise(key: "bugarski", name: "Bugarski čučanj", figure: "bulgarian", prescription: "3 × 8", load: "2 × 16 kg", equipment: "bučice i klupa", alternatives: ["iskoraci", "ekstenzija"], demand: 3, muscles: "kvadriceps, gluteus, core", why: "Iskoraci: noga i dalje radi sama, a ne treba ti klupa."),
            Exercise(key: "iskoraci", name: "Hodajući iskoraci", figure: "lunge", prescription: "3 × 12", load: "2 × 14 kg", equipment: "bučice", alternatives: [], demand: 3, muscles: "kvadriceps, gluteus, core", why: nil),
            Exercise(key: "ekstenzija", name: "Nožna ekstenzija", figure: "legext", prescription: "3 × 15", load: "50 kg", equipment: "mašina", alternatives: [], demand: 1, muscles: "kvadriceps", why: nil),
            Exercise(key: "pregib", name: "Pregib nogu, ležeći", figure: "legcurl", prescription: "3 × 10–12", load: "40 kg", equipment: "mašina", alternatives: ["hip", "trap"], demand: 1, muscles: "zadnja loža", why: "Hip thrust: zadnja loža i gluteus bez mašine za pregib."),
            Exercise(key: "listovi", name: "Listovi, stojeći", figure: "calf", prescription: "4 × 8–12", load: "80 kg", equipment: "mašina", alternatives: ["listoviB", "listoviP"], demand: 1, muscles: "listovi", why: "Sa bučicom na stepeniku: isti pokret, bez mašine."),
            Exercise(key: "listoviB", name: "Listovi sa bučicom", figure: "calf", prescription: "4 × 12", load: "24 kg", equipment: "bučica i stepenik", alternatives: [], demand: 1, muscles: "listovi", why: nil),
            Exercise(key: "listoviP", name: "Listovi na presi", figure: "none", prescription: "4 × 12", load: "120 kg", equipment: "mašina", alternatives: [], demand: 1, muscles: "listovi", why: nil),
            Exercise(key: "sanke", name: "Guranje sanki", figure: "sled", prescription: "6 × 20 m", load: "60 kg", equipment: "sanke", alternatives: ["farmer", "iskoraci"], demand: 3, muscles: "noge, gluteus, core, kondicija", why: "Farmerski hod: isti završni napor, a trebaju samo bučice."),
            Exercise(key: "farmer", name: "Farmerski hod", figure: "farmer", prescription: "5 × 30 m", load: "2 × 32 kg", equipment: "bučice", alternatives: [], demand: 3, muscles: "stisak, trapez, core, noge", why: nil),
            Exercise(key: "klupa", name: "Potisak sa klupe", figure: "bench", prescription: "4 × 5", load: "80 kg", equipment: "šipka i klupa", alternatives: ["kosi", "masinaG", "sklek"], demand: 2, muscles: "grudi, triceps, prednje rame", why: "Kosi potisak bučicama: isti potisak, a ne čekaš klupu sa šipkom."),
            Exercise(key: "kosi", name: "Kosi potisak bučicama", figure: "incline", prescription: "4 × 8–10", load: "2 × 28 kg", equipment: "bučice i klupa", alternatives: ["klupa", "masinaG"], demand: 2, muscles: "gornje grudi, prednje rame, triceps", why: "Ravna klupa sa šipkom: isti potisak, veća kilaža."),
            Exercise(key: "masinaG", name: "Potisak na mašini", figure: "none", prescription: "4 × 10", load: "60 kg", equipment: "mašina", alternatives: [], demand: 2, muscles: "grudi, triceps", why: nil),
            Exercise(key: "sklek", name: "Sklekovi", figure: "none", prescription: "4 × 12", load: "težina tela", equipment: "bez opreme", alternatives: [], demand: 2, muscles: "grudi, triceps, core", why: nil),
            Exercise(key: "propadanja", name: "Propadanja", figure: "none", prescription: "3 × 10", load: "težina tela", equipment: "razboj", alternatives: ["kosi", "sklek"], demand: 2, muscles: "grudi, triceps, prednje rame", why: "Kosi potisak: donji deo grudi radi slično, a razboj nije potreban."),
            Exercise(key: "lat", name: "Lat povlačenje", figure: "pulldown", prescription: "4 × 8", load: "70 kg", equipment: "mašina", alternatives: ["veslanjeS", "veslanjeG"], demand: 2, muscles: "latisimus, biceps", why: "Veslanje šipkom: leđa rade isto, a ne treba lat mašina."),
            Exercise(key: "veslanjeG", name: "Veslanje sa osloncem", figure: "chestrow", prescription: "4 × 8", load: "2 × 26 kg", equipment: "bučice i klupa", alternatives: ["veslanjeS", "lat"], demand: 2, muscles: "srednja leđa, latisimus, biceps", why: "Veslanje šipkom: isti pokret bez klupe."),
            Exercise(key: "veslanjeS", name: "Veslanje šipkom", figure: "barrow", prescription: "4 × 8", load: "70 kg", equipment: "šipka", alternatives: ["veslanjeG", "lat"], demand: 3, muscles: "leđa, biceps, donja leđa, core", why: "Veslanje sa osloncem: isti pokret, a leđa se ne zamaraju držanjem."),
            Exercise(key: "ohp", name: "Potisak iznad glave", figure: "ohp", prescription: "4 × 6", load: "50 kg", equipment: "šipka", alternatives: ["ramena", "lateral"], demand: 3, muscles: "ramena, triceps, core", why: "Sedeći potisak bučicama: isti pokret, stabilniji položaj."),
            Exercise(key: "ramena", name: "Potisak za ramena, sedeći", figure: "seatedpress", prescription: "3 × 10", load: "2 × 20 kg", equipment: "bučice", alternatives: ["ohp", "lateral"], demand: 2, muscles: "ramena, triceps", why: "Stojeći potisak šipkom: isti pokret, bez klupe."),
            Exercise(key: "lateral", name: "Lateralna odručenja", figure: "lateral", prescription: "4 × 15", load: "2 × 8 kg", equipment: "bučice", alternatives: ["face", "ramena"], demand: 1, muscles: "srednje rame", why: "Face pull: ramena i dalje rade, a trebaju samo kabl i uže."),
            Exercise(key: "face", name: "Face pull", figure: "facepull", prescription: "3 × 15", load: "25 kg", equipment: "kabl", alternatives: ["lateral", "veslanjeG"], demand: 1, muscles: "zadnje rame, gornja leđa", why: "Odručenja: ako je kabl zauzet, bučice rade sličan posao."),
            Exercise(key: "biceps", name: "Biceps pregib", figure: "curl", prescription: "3 × 12", load: "30 kg", equipment: "šipka", alternatives: ["cekic"], demand: 1, muscles: "biceps", why: "Čekić pregib: isti pokret sa bučicama."),
            Exercise(key: "cekic", name: "Čekić pregib", figure: "curl", prescription: "3 × 12", load: "2 × 14 kg", equipment: "bučice", alternatives: ["biceps"], demand: 1, muscles: "biceps, podlaktica", why: "Pregib šipkom: isti pokret, veća kilaža."),
            Exercise(key: "triceps", name: "Triceps potisak na kablu", figure: "pushdown", prescription: "3 × 12", load: "30 kg", equipment: "kabl", alternatives: ["propadanja", "sklek"], demand: 1, muscles: "triceps", why: "Propadanja: triceps radi isto, a kabl nije potreban."),
            Exercise(key: "trbuh", name: "Podizanje nogu u visu", figure: "legraise", prescription: "4 × 10", load: "težina tela", equipment: "vratilo", alternatives: ["plank"], demand: 2, muscles: "trbuh, pregibači kuka, stisak", why: "Plank: trbuh radi i bez vratila."),
            Exercise(key: "plank", name: "Plank", figure: "none", prescription: "4 × 40 s", load: "težina tela", equipment: "bez opreme", alternatives: [], demand: 1, muscles: "trbuh, core", why: nil),
        ]
        return Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })
    }()

    static func find(_ key: String) -> Exercise? {
        pool[key] ?? TrainingBook.shared.own.exercises.first { $0.key == key }?.exercise
    }

    /// Čime vežba može da se zameni. Vežba koja je u planu samo zamena nema svoj spisak, pa važi onaj iz koga je.
    static func swaps(_ item: Exercise) -> [String] {
        guard item.alternatives.isEmpty else { return item.alternatives }
        guard let parent = pool.values.filter({ $0.alternatives.contains(item.key) }).min(by: { $0.key < $1.key }) else { return [] }
        return [parent.key] + parent.alternatives.filter { $0 != item.key }
    }

    static func exercise(_ key: String) -> Exercise {
        find(key) ?? Exercise(key: key, name: key, figure: "none", prescription: "3 × 10", load: "", equipment: "", alternatives: [], demand: 2, muscles: "", why: nil)
    }
}
