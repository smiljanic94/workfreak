import Foundation

/// Proizvod iz baze Open Food Facts. Vrednosti su na 100 g, a kod pića na 100 ml.
struct FoodProduct: Equatable {
    var name: String
    var unit: String
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    /// Porcija koju navodi proizvođač.
    var serving: Int?

    static let source = "Open Food Facts"

    /// Vrednosti za pojedenu količinu.
    func amount(_ quantity: Int) -> (kcal: Int, protein: Int, carbs: Int, fat: Int) {
        let part = { (value: Double) in Int((value * Double(quantity) / 100).rounded()) }
        return (part(kcal), part(protein), part(carbs), part(fat))
    }

    /// Bazu popunjavaju korisnici, pa se svaki broj proverava. Bez kalorija proizvod ne vredi ništa.
    init?(json: [String: Any]) {
        guard let product = json["product"] as? [String: Any], let values = product["nutriments"] as? [String: Any] else { return nil }
        func number(_ value: Any?) -> Double? {
            (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
        }
        func gram(_ key: String) -> Double { min(100, max(0, number(values[key]) ?? 0)) }
        guard let kcal = number(values["energy-kcal_100g"]) ?? number(values["energy-kj_100g"]).map({ $0 / 4.184 }), (0...900).contains(kcal) else { return nil }
        let title = (product["product_name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let brand = (product["brands"] as? String ?? "").split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let full = title.localizedCaseInsensitiveContains(brand) || brand.isEmpty ? title : "\(brand) \(title)"
        name = String(full.trimmingCharacters(in: .whitespaces).prefix(60))
        unit = (product["product_quantity_unit"] as? String)?.lowercased() == "ml" ? "ml" : "g"
        self.kcal = kcal
        protein = gram("proteins_100g")
        carbs = gram("carbohydrates_100g")
        fat = gram("fat_100g")
        serving = number(product["serving_quantity"]).flatMap { (1...1000).contains($0) ? Int($0.rounded()) : nil }
    }
}

enum FoodLookup {
    enum Failure: LocalizedError {
        case unknown, offline

        var errorDescription: String? {
            switch self {
            case .unknown: return L("Ovog proizvoda nema u bazi. Slikaj nalepnicu ili ga unesi ručno.")
            case .offline: return L("Baza proizvoda se ne javlja. Proveri internet i pokušaj ponovo.")
            }
        }
    }

    /// Bez kolačića i keša, i bez verzije aplikacije i jezika telefona koje bi iOS sam dodao: baza dobija samo broj sa pakovanja.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpShouldSetCookies = false
        config.httpAdditionalHeaders = ["User-Agent": "Workfreak", "Accept-Language": "en"]
        return URLSession(configuration: config)
    }()

    static func isCode(_ text: String) -> Bool {
        (8...14).contains(text.count) && text.allSatisfy { $0.isASCII && $0.isNumber }
    }

    static func product(_ code: String) async throws -> FoodProduct {
        guard isCode(code), let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,brands,product_quantity_unit,serving_quantity,nutriments") else { throw Failure.unknown }
        guard let (data, response) = try? await session.data(from: url), let status = (response as? HTTPURLResponse)?.statusCode else { throw Failure.offline }
        if status == 404 { throw Failure.unknown }
        guard status == 200 else { throw Failure.offline }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let product = FoodProduct(json: json) else { throw Failure.unknown }
        return product
    }
}
