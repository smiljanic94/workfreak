import Foundation

/// Deo poruke, isti za svaku firmu. U njen oblik ga prevodi `AssistantProvider`.
enum AssistantPart {
    case text(String)
    /// JPEG koji je već iscrtan iznova, bez metapodataka.
    case image(Data)
    case toolCall(id: String, name: String, input: [String: Any])
    case toolResult(id: String, text: String)
}

struct AssistantMessage {
    enum Role: String {
        case user, assistant
    }

    var role: Role
    var parts: [AssistantPart]
    /// Odgovor tačno onakav kakav je stigao, zajedno sa razmišljanjem. Dok traje krug sa alatima vraća se neizmenjen,
    /// a na kraju kruga se briše i ostaju samo `parts`. Čita ga samo firma od koje je stigao.
    var original: Original?

    struct Original {
        var company: AssistantCompany
        var items: [[String: Any]]
    }
}

/// Alat koji asistent sme da pozove. `schema` je JSON šema ulaza.
struct AssistantTool {
    var name: String
    var description: String
    var schema: [String: Any]
}

/// Firma čiji model odgovara. Zna samo oblik zahteva i odgovora.
/// Pristanak, ključ, porodični server i slanje su u `AssistantClient`, isti za sve.
protocol AssistantProvider {
    var company: AssistantCompany { get }

    /// Model koji odgovara. Vidi se u Nalogu, uz ono što se šalje.
    var model: String { get }

    /// Zahtev koji ide pravo firmi, sopstvenim ključem, još bez sadržaja.
    func request(key: String) -> URLRequest

    /// Razgovor sa alatima.
    func chatBody(system: String, messages: [AssistantMessage], tools: [AssistantTool]) -> [String: Any]
    /// Baca `AssistantError.noResult` kad je odgovor prekinut, da se nepotpun poziv alata ne izvrši.
    func chatReply(from json: [String: Any]) throws -> AssistantMessage

    /// Jedan odgovor kao JSON po zadatoj šemi.
    func formBody(system: String, parts: [AssistantPart], schema: [String: Any]) -> [String: Any]
    func formReply(from json: [String: Any]) throws -> [String: Any]
}
