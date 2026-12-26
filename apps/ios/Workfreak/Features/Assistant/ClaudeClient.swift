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
            return L("Claude je odbio zahtev (\(code)): \(message)")
        case .proxy(let message):
            return message
        case .noResult:
            return L("Claude nije dao potpun odgovor. Pokušaj ponovo.")
        }
    }
}

/// Poziv Claudea: preko porodičnog servera ako je telefon povezan pozivnim kodom, inače direktno sopstvenim ključem.
/// Šalju se slika tanjira bez metapodataka, tekst poruka i brojevi dana: bez imena, lokacije i drugih ličnih podataka.
enum ClaudeClient {
    static let model = "claude-sonnet-5-6"
    /// Model razmišlja pre odgovora i to se računa u ovu granicu, pa mala vrednost preseče odgovor.
    private static let maxTokens = 4096
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    static func estimateMeal(from image: UIImage) async throws -> MealEstimate {
        try checkAccess()
        guard let jpeg = strippedJPEG(from: image) else { throw ClaudeError.badImage }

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
        let imageSource: [String: String] = [
            "type": "base64",
            "media_type": "image/jpeg",
            "data": jpeg.base64EncodedString(),
        ]
        let imageBlock: [String: Any] = ["type": "image", "source": imageSource]
        let textBlock: [String: Any] = ["type": "text", "text": "Proceni ovaj obrok."]
        let input = try await structured(system: system, content: [imageBlock, textBlock], schema: schema)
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

    /// Razgovor sa asistentom: vraća blokove odgovora (tekst i pozive alata).
    static func converse(system: String, messages: [[String: Any]], tools: [[String: Any]]) async throws -> [[String: Any]] {
        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "messages": messages,
        ]
        if !tools.isEmpty {
            body["tools"] = tools
        }
        let json = try await post(body)
        // Prekinut odgovor može da nosi nepotpun poziv alata, pa se ne izvršava.
        guard ["end_turn", "tool_use"].contains(json["stop_reason"] as? String) else {
            throw ClaudeError.noResult
        }
        return json["content"] as? [[String: Any]] ?? []
    }

    /// Jedan odgovor u zadatom obliku: Claude vraća JSON po datoj šemi.
    /// Prinudni izbor alata (`tool_choice`) ovaj model odbija, pa se oblik traži preko `output_config`.
    static func structured(system: String, content: [[String: Any]], schema: [String: Any]) async throws -> [String: Any] {
        let format: [String: Any] = ["type": "json_schema", "schema": schema]
        let outputConfig: [String: Any] = ["effort": "low", "format": format]
        let message: [String: Any] = ["role": "user", "content": content]
        let body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "output_config": outputConfig,
            "messages": [message],
        ]
        let json = try await post(body)
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard json["stop_reason"] as? String == "end_turn",
              let text = blocks.last(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let fields = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
            throw ClaudeError.noResult
        }
        return fields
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

    private static func checkAccess() throws {
        guard KeychainStore.isConnected else { throw ClaudeError.missingKey }
        guard AssistantConsent.given else { throw ClaudeError.noConsent }
    }

    /// Zahtevi ka Claudeu imaju svoju sesiju, da povlačenje pristanka prekine baš njih.
    private static let session = URLSession(configuration: .default)

    static func cancelAll() {
        session.getAllTasks { $0.forEach { $0.cancel() } }
    }

    /// Jedino mesto odakle podaci odlaze sa telefona ka Claudeu, pa se pristanak proverava ovde, pre svakog zahteva.
    private static func post(_ body: [String: Any]) async throws -> [String: Any] {
        try checkAccess()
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
            (data, response) = try await session.data(for: request)
        } catch {
            try checkAccess()
            if viaServer {
                throw ClaudeError.proxy(L("Server nije dostupan. Proveri mrežu, pa pokušaj ponovo."))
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
                throw ClaudeError.proxy(FamilyServer.problem(status: status, serverText: message, redeeming: false))
            }
            throw ClaudeError.http(status, message ?? L("nepoznata greška"))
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
