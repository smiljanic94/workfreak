import Foundation
import UIKit

/// Procena obroka koju vrati Claude: sastojci sa gramažom i makrosima.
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

enum ClaudeError: LocalizedError {
    case missingKey
    case badImage
    case http(Int, String)
    case proxy(String)
    case noResult

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Asistent nije povezan. Unesi pozivni kod ili API ključ u Nalogu (avatar gore desno)."
        case .badImage:
            return "Slika nije mogla da se pripremi za slanje."
        case .http(let code, let message):
            return "Claude je odbio zahtev (\(code)): \(message)"
        case .proxy(let message):
            return message
        case .noResult:
            return "Claude nije vratio procenu. Pokušaj ponovo ili unesi ručno."
        }
    }
}

/// Poziv Claudea: preko porodičnog servera ako je telefon povezan pozivnim kodom, inače direktno sopstvenim ključem.
/// Šalju se slika tanjira bez metapodataka, tekst poruka i brojevi dana: bez imena, lokacije i drugih ličnih podataka.
enum ClaudeClient {
    static let model = "claude-sonnet-5-6"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    static func estimateMeal(from image: UIImage) async throws -> MealEstimate {
        guard KeychainStore.isConnected else { throw ClaudeError.missingKey }
        guard let jpeg = strippedJPEG(from: image) else { throw ClaudeError.badImage }

        let itemSchema: [String: Any] = [
            "type": "object",
            "properties": [
                "name": ["type": "string", "description": "Sastojak na srpskom, latinicom"],
                "grams": ["type": "integer"],
                "kcal": ["type": "integer"],
                "protein_g": ["type": "integer"],
                "carbs_g": ["type": "integer"],
                "fat_g": ["type": "integer"],
            ],
            "required": ["name", "grams", "kcal", "protein_g", "carbs_g", "fat_g"],
        ]
        let itemsProperty: [String: Any] = ["type": "array", "items": itemSchema]
        let properties: [String: Any] = [
            "name": ["type": "string", "description": "Kratak naziv obroka na srpskom, latinicom, do pet reči"],
            "items": itemsProperty,
            "note": ["type": "string", "description": "Jedna kratka rečenica: šta je u proceni najmanje sigurno"],
        ]
        let inputSchema: [String: Any] = [
            "type": "object",
            "properties": properties,
            "required": ["name", "items", "note"],
        ]
        let tool: [String: Any] = [
            "name": "upisi_obrok",
            "description": "Upisuje procenu obroka sa fotografije u dnevnik ishrane.",
            "input_schema": inputSchema,
        ]
        let system = """
        Procenjuješ obrok sa fotografije za dnevnik ishrane. Razloži ga na sastojke i za svaki proceni gramažu, \
        kalorije, proteine, ugljene hidrate i masti. Veličinu porcije proceni prema tanjiru i priboru. \
        Budi realan: ne potcenjuj ulje, sosove i prilog. Piši na srpskom, latinicom. \
        Ako na slici nema hrane, vrati prazan spisak sastojaka i to reci u napomeni.
        """
        let imageSource: [String: String] = [
            "type": "base64",
            "media_type": "image/jpeg",
            "data": jpeg.base64EncodedString(),
        ]
        let imageBlock: [String: Any] = ["type": "image", "source": imageSource]
        let textBlock: [String: Any] = ["type": "text", "text": "Proceni ovaj obrok."]
        let message: [String: Any] = ["role": "user", "content": [imageBlock, textBlock]]
        let toolChoice: [String: String] = ["type": "tool", "name": "upisi_obrok"]
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": system,
            "tools": [tool],
            "tool_choice": toolChoice,
            "messages": [message],
        ]

        let json = try await post(body)
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let input = blocks.first(where: { $0["type"] as? String == "tool_use" })?["input"] as? [String: Any] else {
            throw ClaudeError.noResult
        }
        let rawItems = input["items"] as? [[String: Any]] ?? []
        let items = rawItems.map { raw in
            MealEstimate.Item(
                name: raw["name"] as? String ?? "Sastojak",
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

    /// Razgovor sa asistentom: vraća blokove odgovora (tekst i pozive alata).
    static func converse(system: String, messages: [[String: Any]], tools: [[String: Any]]) async throws -> [[String: Any]] {
        var body: [String: Any] = [
            "model": model,
            "max_tokens": 700,
            "system": system,
            "messages": messages,
        ]
        if !tools.isEmpty {
            body["tools"] = tools
        }
        let json = try await post(body)
        return json["content"] as? [[String: Any]] ?? []
    }

    /// Jedan odgovor u zadatom obliku: Claude mora da pozove dati alat, a vraćaju se polja koja je popunio.
    static func structured(system: String, prompt: String, tool: [String: Any]) async throws -> [String: Any] {
        let name = tool["name"] as? String ?? ""
        let toolChoice: [String: String] = ["type": "tool", "name": name]
        let message: [String: Any] = ["role": "user", "content": prompt]
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 400,
            "system": system,
            "tools": [tool],
            "tool_choice": toolChoice,
            "messages": [message],
        ]
        let json = try await post(body)
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let input = blocks.first(where: { $0["type"] as? String == "tool_use" })?["input"] as? [String: Any] else {
            throw ClaudeError.noResult
        }
        return input
    }

    /// Slika kao blok poruke, već bez metapodataka.
    static func imageBlock(from image: UIImage) -> [String: Any]? {
        guard let jpeg = strippedJPEG(from: image) else { return nil }
        let source: [String: String] = [
            "type": "base64",
            "media_type": "image/jpeg",
            "data": jpeg.base64EncodedString(),
        ]
        return ["type": "image", "source": source]
    }

    private static func post(_ body: [String: Any]) async throws -> [String: Any] {
        // Token člana ima prednost: zahtev tada ide preko porodičnog servera, koji dodaje ključ.
        // Bez tokena se koristi sopstveni ključ, pravo ka Anthropic-u.
        var request: URLRequest
        var viaServer = false
        if let token = KeychainStore.readToken(), let base = FamilyServer.baseURL {
            request = URLRequest(url: base.appendingPathComponent("v1/messages"))
            request.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
            viaServer = true
        } else if let key = KeychainStore.readKey() {
            request = URLRequest(url: endpoint)
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            throw ClaudeError.missingKey
        }
        request.httpMethod = "POST"
        request.timeoutInterval = viaServer ? 100 : 60
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            if viaServer {
                throw ClaudeError.proxy("Server nije dostupan. Proveri mrežu, pa pokušaj ponovo.")
            }
            throw error
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let json else {
            let message = (json?["error"] as? [String: Any])?["message"] as? String
            if viaServer {
                throw ClaudeError.proxy(message ?? "Server je vratio grešku (\(status)).")
            }
            throw ClaudeError.http(status, message ?? "nepoznata greška")
        }
        return json
    }

    static func int(_ value: Any?) -> Int {
        guard let number = value as? NSNumber else { return 0 }
        return max(0, Int(number.doubleValue.rounded()))
    }

    /// Slika se iscrtava iznova u manjoj veličini, pa u njoj ne ostaju lokacija ni drugi metapodaci.
    private static func strippedJPEG(from image: UIImage) -> Data? {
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
