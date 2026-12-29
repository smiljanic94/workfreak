import Foundation

/// Jedna urađena serija: kilaža i ponavljanja. Kod sanki i plenka „ponavljanja“ su metri ili sekunde.
struct SetEntry: Equatable {
    var kg: Double
    var reps: Int

    // MARK: Zapis

    /// Serije kao „100.0x5;102.5x4“; „-“ je serija za koju se kilaža ne zna. Kad se ne zna nijedna, zapis je prazan.
    static func text(_ list: [SetEntry?]) -> String {
        list.contains { $0 != nil } ? list.map { $0.map { "\($0.kg)x\($0.reps)" } ?? "-" }.joined(separator: ";") : ""
    }

    /// Prvih `count` serija iz zapisa. Višak se ne čita, a manjak znači da se kilaža ne zna.
    static func list(_ text: String, count: Int) -> [SetEntry?] {
        let parsed = text.split(separator: ";").map(parse)
        return (0..<max(0, count)).map { $0 < parsed.count ? parsed[$0] : nil }
    }

    private static func parse(_ text: Substring) -> SetEntry? {
        let parts = text.split(separator: "x")
        guard parts.count == 2, let kg = Double(parts[0]), let reps = Int(parts[1]) else { return nil }
        return SetEntry(kg: kg, reps: reps)
    }

    // MARK: Računica

    /// Šta će upisati sledeća serija: ono što je namešteno (`kg`, `reps`), inače kao malopre, inače kao prošli put.
    static func next(_ item: Exercise, done: [SetEntry?], last: [SetEntry], start: Double, kg: Double? = nil, reps: Int? = nil) -> SetEntry {
        let weight = kg ?? done.compactMap { $0 }.last?.kg ?? start
        var count = item.repRange.lowerBound
        if last.indices.contains(done.count), last[done.count].kg == weight {
            count = last[done.count].reps
        }
        return SetEntry(kg: weight, reps: reps ?? count)
    }

    /// Spaja iste serije upisane na dva mesta: ostaje duži spisak, a poznata kilaža dopunjava nepoznatu.
    static func merged(_ mine: [SetEntry?], _ theirs: [SetEntry?]) -> [SetEntry?] {
        (0..<max(mine.count, theirs.count)).map { index in
            (index < mine.count ? mine[index] : nil) ?? (index < theirs.count ? theirs[index] : nil)
        }
    }

    /// Podignuto ukupno u kilogramima: kilaža puta ponavljanja, a bučice se broje dvaput.
    /// Metri i sekunde nisu ponavljanja, pa se sanke i plenk ne računaju. Sopstvena težina takođe ne.
    static func lifted(_ item: Exercise, _ list: [SetEntry?]) -> Double {
        guard item.repUnit.isEmpty else { return 0 }
        return list.compactMap { $0 }.reduce(0) { $0 + $1.kg * Double($1.reps) } * (item.isPair ? 2 : 1)
    }

    /// „102,5 kg × 5“, „2 × 16 kg × 8“, a svojom težinom samo „12 pon.“ ili „40 s“.
    func label(_ item: Exercise) -> String {
        let unit = item.repUnit
        if item.isBodyweight && kg == 0 { return "\(reps) " + (unit.isEmpty ? L("pon.") : unit) }
        return item.loadLabel(kg) + " × \(reps)" + (unit.isEmpty ? "" : " " + unit)
    }
}
