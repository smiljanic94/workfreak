import Foundation
import UIKit

/// Procena obroka koju vrati asistent: sastojci sa gramažom i makrosima.
struct MealEstimate {
    struct Item: Identifiable {
        let id = UUID()
        var name: String
        var grams: Int
        var kcal: Int
        var protein: Int
        var carbs: Int
        var fat: Int
    }

    var name: String
    var items: [Item]
    var note: String
}

enum AssistantError: LocalizedError {
    case missingKey
    case noConsent
    case badImage
    case http(Int, String)
    case proxy(String)
    case noResult

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return L("Asistent nije povezan. Unesi pozivni kod ili API ključ u Nalogu (avatar gore desno).")
        case .noConsent:
            return L("Asistent čeka tvoj pristanak. Daj ga u Nalogu, pod Asistent.")
        case .badImage:
            return L("Slika nije mogla da se pripremi za slanje.")
        case .http(let code, let message):
            return L("Asistent je odbio zahtev (\(code)): \(message)")
        case .proxy(let message):
            return message
        case .noResult:
            return L("Asistent nije dao potpun odgovor. Pokušaj ponovo.")
        }
    }
}

/// Poziv asistenta: preko porodičnog servera ako je telefon povezan pozivnim kodom, inače direktno sopstvenim ključem.
/// Šalju se slika tanjira bez metapodataka, tekst poruka i brojevi dana: bez imena, lokacije i drugih ličnih podataka.
/// Oblik zahteva i odgovora zna `AssistantProvider`.
enum AssistantClient {
    static func estimateMeal(from image: UIImage) async throws -> MealEstimate {
        try checkAccess()
        guard let jpeg = strippedJPEG(from: image) else { throw AssistantError.badImage }

        let itemSchema: [String: Any] = [
            "type": "object",
            "properties": [
                "name": ["type": "string", "description": "Sastojak na \(AppLanguage.shared.current.promptName)"],
                "grams": ["type": "integer"],
                "kcal": ["type": "integer"],
                "protein_g": ["type": "integer"],
                "carbs_g": ["type": "integer"],
                "fat_g": ["type": "integer"],
            ],
            "required": ["name", "grams", "kcal", "protein_g", "carbs_g", "fat_g"],
            "additionalProperties": false,
        ]
        let itemsProperty: [String: Any] = ["type": "array", "items": itemSchema]
        let properties: [String: Any] = [
            "name": ["type": "string", "description": "Kratak naziv obroka na \(AppLanguage.shared.current.promptName), do pet reči"],
            "items": itemsProperty,
            "note": ["type": "string", "description": "Jedna kratka rečenica: šta je u proceni najmanje sigurno"],
        ]
        let schema: [String: Any] = [
            "type": "object",
            "properties": properties,
            "required": ["name", "items", "note"],
            "additionalProperties": false,
        ]
        let system = """
        Procenjuješ obrok sa fotografije za dnevnik ishrane. Razloži ga na sastojke i za svaki proceni gramažu, \
        kalorije, proteine, ugljene hidrate i masti. Veličinu porcije proceni prema tanjiru i priboru. \
        Budi realan: ne potcenjuj ulje, sosove i prilog. Piši na \(AppLanguage.shared.current.promptName). \
        Ako na slici nema hrane, vrati prazan spisak sastojaka i to reci u napomeni.
        """
        let input = try await structured(system: system, parts: [.image(jpeg), .text("Proceni ovaj obrok.")], schema: schema)
        let rawItems = input["items"] as? [[String: Any]] ?? []
        let items = rawItems.map { raw in
            MealEstimate.Item(
                name: raw["name"] as? String ?? L("Sastojak"),
                grams: int(raw["grams"]),
                kcal: int(raw["kcal"]),
                protein: int(raw["protein_g"]),
                carbs: int(raw["carbs_g"]),
                fat: int(raw["fat_g"])
            )
        }
        return MealEstimate(
            name: input["name"] as? String ?? "",
            items: items,
            note: input["note"] as? String ?? ""
        )
    }

    /// Razgovor sa asistentom: vraća njegovu poruku, sa tekstom i pozivima alata.
    static func converse(system: String, messages: [AssistantMessage], tools: [AssistantTool]) async throws -> AssistantMessage {
        let (provider, json) = try await post { $0.chatBody(system: system, messages: messages, tools: tools) }
        return try provider.chatReply(from: json)
    }

    /// Jedan odgovor u zadatom obliku: JSON po datoj šemi.
    static func structured(system: String, parts: [AssistantPart], schema: [String: Any]) async throws -> [String: Any] {
        let (provider, json) = try await post { $0.formBody(system: system, parts: parts, schema: schema) }
        return try provider.formReply(from: json)
    }

    private static func checkAccess() throws {
        guard KeychainStore.isConnected else { throw AssistantError.missingKey }
        guard AssistantConsent.given else { throw AssistantError.noConsent }
    }

    /// Zahtevi asistenta imaju svoju sesiju, da povlačenje pristanka prekine baš njih.
    #if DEBUG
    private static let session = URLSession(configuration: TestAssistant.configuration)
    #else
    private static let session = URLSession(configuration: .default)
    #endif

    static func cancelAll() {
        session.getAllTasks { $0.forEach { $0.cancel() } }
    }

    /// Jedino mesto odakle podaci odlaze sa telefona ka asistentu, pa se pristanak proverava ovde, pre svakog zahteva.
    /// Telo pravi firma kojoj zahtev ide, a vraća se zajedno sa odgovorom, da ga ista firma i pročita.
    private static func post(_ body: (any AssistantProvider) -> [String: Any]) async throws -> (any AssistantProvider, [String: Any]) {
        try checkAccess()
        // Token člana ima prednost: zahtev tada ide preko porodičnog servera, koji dodaje ključ i prima samo Claude.
        // Bez tokena se koristi sopstveni ključ, pravo ka firmi čiji je.
        let provider: any AssistantProvider
        var request: URLRequest
        var viaServer = false
        if let token = KeychainStore.readToken(), let base = FamilyServer.baseURL {
            provider = AssistantCompany.anthropic.provider
            request = URLRequest(url: base.appendingPathComponent("v1/messages"))
            request.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
            viaServer = true
        } else if let own = KeychainStore.ownKey {
            provider = own.company.provider
            request = provider.request(key: own.key)
        } else {
            throw AssistantError.missingKey
        }
        guard AssistantConsent.given(for: provider.company) else { throw AssistantError.noConsent }
        request.httpMethod = "POST"
        request.timeoutInterval = 100
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body(provider))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            try checkAccess()
            if viaServer {
                throw AssistantError.proxy(L("Server nije dostupan. Proveri mrežu, pa pokušaj ponovo."))
            }
            throw error
        }
        // Pristanak povučen dok je odgovor stizao: odgovor se odbacuje.
        try checkAccess()
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let json else {
            let message = (json?["error"] as? [String: Any])?["message"] as? String
            if viaServer {
                throw AssistantError.proxy(FamilyServer.problem(status: status, serverText: message, redeeming: false))
            }
            throw AssistantError.http(status, message ?? L("nepoznata greška"))
        }
        return (provider, json)
    }

    static func int(_ value: Any?) -> Int {
        guard let number = value as? NSNumber else { return 0 }
        return max(0, Int(number.doubleValue.rounded()))
    }

    /// Slika se iscrtava iznova u manjoj veličini, pa u njoj ne ostaju lokacija ni drugi metapodaci.
    static func strippedJPEG(from image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, 1280 / longest)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let redrawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return redrawn.jpegData(compressionQuality: 0.75)
    }
}
