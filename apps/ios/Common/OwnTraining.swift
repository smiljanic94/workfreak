import Foundation
import Observation

/// Treninzi i vežbe koje je korisnik sam sastavio. Čuvaju se na telefonu, a sat i vidžet dobijaju kopiju.
struct OwnTraining: Codable, Equatable {
    enum Gear: String, Codable, CaseIterable {
        case barbell, dumbbell, machine, cable, body

        /// Tekst na srpskom, isti kao u planu, pa ima i prevod i korak kilaže.
        var text: String {
            switch self {
            case .barbell: return "šipka"
            case .dumbbell: return "bučice"
            case .machine: return "mašina"
            case .cable: return "kabl"
            case .body: return "bez opreme"
            }
        }

        var name: String { L(key: text) }
    }

    /// Šta se broji u seriji.
    enum Count: String, Codable, CaseIterable {
        case reps, seconds, meters

        fileprivate var suffix: String {
            switch self {
            case .reps: return ""
            case .seconds: return " s"
            case .meters: return " m"
            }
        }

        var name: String {
            switch self {
            case .reps: return L("Ponavljanja")
            case .seconds: return L("Sekunde")
            case .meters: return L("Metri")
            }
        }
    }

    struct Item: Codable, Equatable, Identifiable {
        var key: String
        var name: String
        var gear: Gear
        var sets: Int
        var amount: Int
        var count: Count
        /// Polazna kilaža; kod bučica je to jedna bučica.
        var kg: Double
        /// Sklonjena iz izbora. Ne briše se, da raniji zapisi zadrže naziv.
        var hidden: Bool?
        var id: String { key }

        var exercise: Exercise {
            let load = gear == .body ? "težina tela" : (gear == .dumbbell ? "2 × " : "") + "\(Fmt.kilos(kg)) kg"
            return Exercise(
                key: key, name: name, figure: "none", prescription: "\(sets) × \(amount)\(count.suffix)", load: load,
                equipment: gear.text, alternatives: [], demand: gear == .barbell ? 3 : 2, muscles: "", why: nil,
                ownKg: gear == .body ? 0 : kg
            )
        }
    }

    struct Workout: Codable, Equatable, Identifiable {
        var key: String
        var name: String
        var list: [String]
        var id: String { key }
    }

    var workouts: [Workout] = []
    var exercises: [Item] = []

    static let maxWorkouts = 20
    static let maxExercises = 12
    static let maxSets = 6

    static func newKey() -> String { "own-" + UUID().uuidString.prefix(8).lowercased() }
}

/// Jedno mesto sa kog svi čitaju sopstvene treninge. Prikaz koji ih čita sam se osveži.
@Observable
final class TrainingBook {
    static let shared = TrainingBook()

    private static let key = "training.own"
    private static let loadsKey = "training.loads"
    private static let lastKey = "training.last"
    private static let energyKey = "training.energy"

    private(set) var own: OwnTraining
    /// Samo na satu: kilaže sa kojima korisnik radi, po vežbi. Računa ih telefon.
    private(set) var loads: [String: Double]
    /// Samo na satu: serije od prošlog puta, po vežbi, u zapisu iz `SetEntry.text`.
    private var last: [String: String]
    /// Energija za jedan dan. Sutra se kreće iznova.
    private(set) var pick: EnergyPick?

    struct EnergyPick: Codable, Equatable {
        var day: Double
        var value: DayEnergy
        /// Izabrao ju je korisnik; inače je izvedena iz sna i sme sama da se promeni.
        var chosen: Bool
    }

    /// Koliko korisnik danas može. Dok se ne zna, dan je običan.
    var energy: DayEnergy {
        guard let pick, pick.day == TrainingSnapshot.today else { return .normal }
        return pick.value
    }

    private init() {
        // Vidžet nema svoje, pa čita kopiju iz zajedničke grupe.
        own = Self.stored(Self.key) ?? GlanceStore.read(OwnTraining.self, Self.key) ?? OwnTraining()
        loads = Self.stored(Self.loadsKey) ?? [:]
        last = Self.stored(Self.lastKey) ?? [:]
        pick = Self.stored(Self.energyKey)
    }

    /// Korisnikov izbor, i vraćanje na prethodni.
    func choose(_ value: DayEnergy) {
        keep(EnergyPick(day: TrainingSnapshot.today, value: value, chosen: true))
    }

    /// Loš san ili loš dan unapred bira lakši trening. Korisnikov izbor za danas se ne dira.
    func suggest(tired: Bool) {
        let today = TrainingSnapshot.today
        if let pick, pick.day == today, pick.chosen { return }
        let value: DayEnergy = tired ? .low : .normal
        guard value != energy else { return }
        keep(EnergyPick(day: today, value: value, chosen: false))
    }

    func keep(_ next: EnergyPick?) {
        guard next != pick else { return }
        pick = next
        if let next {
            UserDefaults.standard.set(try? JSONEncoder().encode(next), forKey: Self.energyKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.energyKey)
        }
    }

    private static func stored<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    func save(_ next: OwnTraining) {
        own = next
        UserDefaults.standard.set(try? JSONEncoder().encode(next), forKey: Self.key)
        GlanceStore.save(next, Self.key)
    }

    func removeAll() {
        own = OwnTraining()
        UserDefaults.standard.removeObject(forKey: Self.key)
        GlanceStore.save(OwnTraining?.none, Self.key)
        keep(nil)
    }

    /// Vidžet živi i između dva osvežavanja, pa pre crtanja čita ponovo.
    func reload() {
        let fresh = GlanceStore.read(OwnTraining.self, Self.key) ?? OwnTraining()
        if fresh != own { own = fresh }
    }

    /// Na satu: preuzima ono što je poslao telefon.
    func adopt(_ catalog: TrainingCatalog) {
        if catalog.own != own { save(catalog.own) }
        if let pick = catalog.energy { keep(pick) }
        if let sets = catalog.last, sets != last {
            last = sets
            UserDefaults.standard.set(try? JSONEncoder().encode(last), forKey: Self.lastKey)
        }
        guard catalog.loads != loads else { return }
        loads = catalog.loads
        UserDefaults.standard.set(try? JSONEncoder().encode(loads), forKey: Self.loadsKey)
    }

    /// Kilaža od koje sat kreće, i serije od prošlog puta.
    func startKg(_ item: Exercise) -> Double { loads[item.key] ?? item.startKg }

    func lastSets(_ item: Exercise) -> [SetEntry] {
        let text = last[item.key] ?? ""
        return SetEntry.list(text, count: text.split(separator: ";").count).compactMap { $0 }
    }

    /// Kilaža kako se čita na satu. Dok telefon ne javi svoju, ona iz plana.
    func load(_ item: Exercise) -> String {
        loads[item.key].map(item.loadLabel) ?? item.load
    }
}

/// Ono što sat ne može sam da zna: sopstveni treninzi i kilaže. Putuje uz stanje treninga, ali ne učestvuje u spajanju serija.
struct TrainingCatalog: Codable, Equatable {
    var own: OwnTraining
    var loads: [String: Double]
    /// Serije od prošlog puta, da sat predloži ista ponavljanja kao telefon.
    var last: [String: String]?
    /// Po njoj sat bira iste vežbe kad se tip promeni na njemu.
    var energy: TrainingBook.EnergyPick?

    private static let key = "catalog"

    init(own: OwnTraining, loads: [String: Double], last: [String: String], energy: TrainingBook.EnergyPick?) {
        self.own = own
        self.loads = loads
        self.last = last
        self.energy = energy
    }

    /// `nil` kad ga je poslala starija verzija, koja za njega ne zna.
    init?(dictionary: [String: Any]) {
        guard let data = dictionary[Self.key] as? Data, let value = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = value
    }

    func adding(to dictionary: [String: Any]) -> [String: Any] {
        var values = dictionary
        values[Self.key] = try? JSONEncoder().encode(self)
        return values
    }
}
