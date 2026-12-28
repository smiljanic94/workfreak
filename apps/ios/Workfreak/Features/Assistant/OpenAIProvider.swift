import Foundation

/// OpenAI: Responses API.
struct OpenAIProvider: AssistantProvider {
    let company = AssistantCompany.openai
    let model = "gpt-6.2-sol"
    /// Razmišljanje se računa u ovu granicu. OpenAI za početak savetuje bar toliko.
    private static let maxTokens = 25_000
    private static let endpoint = URL(string: "https://api.openai.com/v1/responses")!

    func request(key: String) -> URLRequest {
        var request = URLRequest(url: Self.endpoint)
        request.setValue("Bearer " + key, forHTTPHeaderField: "authorization")
        return request
    }

    // MARK: Razgovor

    func chatBody(system: String, messages: [AssistantMessage], tools: [AssistantTool]) -> [String: Any] {
        var body = body(system: system, messages: messages, effort: "medium")
        if !tools.isEmpty {
            // Strogi oblik traži da sva polja budu obavezna, a alati imaju i neobavezna.
            body["tools"] = tools.map { tool -> [String: Any] in
                ["type": "function", "name": tool.name, "description": tool.description, "parameters": tool.schema, "strict": false]
            }
        }
        return body
    }

    func chatReply(from json: [String: Any]) throws -> AssistantMessage {
        let output = try Self.output(json)
        var parts: [AssistantPart] = []
        for item in output {
            switch item["type"] as? String {
            case "message":
                for piece in item["content"] as? [[String: Any]] ?? [] {
                    // Kad odbije da odgovori, razlog stoji u `refusal`, pa ga korisnik vidi kao odgovor.
                    if let text = piece["text"] as? String ?? piece["refusal"] as? String { parts.append(.text(text)) }
                }
            case "function_call":
                // Ulaz je JSON u tekstu. Ako ne može da se pročita, ne izvršava se nijedan alat.
                guard let id = item["call_id"] as? String, let name = item["name"] as? String,
                      let input = Self.object(item["arguments"] as? String) else { throw AssistantError.noResult }
                parts.append(.toolCall(id: id, name: name, input: input))
            default:
                break
            }
        }
        return AssistantMessage(role: .assistant, parts: parts, original: .init(company: company, items: output))
    }

    // MARK: Odgovor po šemi

    func formBody(system: String, parts: [AssistantPart], schema: [String: Any]) -> [String: Any] {
        var body = body(system: system, messages: [AssistantMessage(role: .user, parts: parts)], effort: "low")
        let format: [String: Any] = ["type": "json_schema", "name": "odgovor", "schema": schema, "strict": true]
        body["text"] = ["format": format]
        return body
    }

    func formReply(from json: [String: Any]) throws -> [String: Any] {
        let pieces = try Self.output(json)
            .filter { $0["type"] as? String == "message" }
            .flatMap { $0["content"] as? [[String: Any]] ?? [] }
        guard let fields = Self.object(pieces.last { $0["type"] as? String == "output_text" }?["text"] as? String) else {
            throw AssistantError.noResult
        }
        return fields
    }

    // MARK: Prevod poruka

    private func body(system: String, messages: [AssistantMessage], effort: String) -> [String: Any] {
        [
            "model": model,
            "max_output_tokens": Self.maxTokens,
            // Bez ovoga OpenAI čuva svaki odgovor 30 dana.
            "store": false,
            "reasoning": ["effort": effort],
            "instructions": system,
            "input": messages.flatMap(items),
        ]
    }

    /// Jedna poruka je ovde jedna ili više stavki: tekst sa slikom, svaki poziv alata i svaki njegov rezultat posebno.
    private func items(_ message: AssistantMessage) -> [[String: Any]] {
        if let original = message.original, original.company == company { return original.items }
        var items: [[String: Any]] = []
        var content: [[String: Any]] = []
        for part in message.parts {
            switch part {
            case .text(let text):
                if message.role == .assistant {
                    items.append(["role": "assistant", "content": text])
                } else {
                    content.append(["type": "input_text", "text": text])
                }
            case .image(let jpeg):
                content.append(["type": "input_image", "image_url": "data:image/jpeg;base64," + jpeg.base64EncodedString()])
            case .toolCall(let id, let name, let input):
                let data = (try? JSONSerialization.data(withJSONObject: input)) ?? Data("{}".utf8)
                items.append(["type": "function_call", "call_id": id, "name": name, "arguments": String(decoding: data, as: UTF8.self)])
            case .toolResult(let id, let text):
                items.append(["type": "function_call_output", "call_id": id, "output": text])
            }
        }
        if !content.isEmpty { items.append(["role": "user", "content": content]) }
        return items
    }

    /// Prekinut odgovor ima `status` „incomplete“ i ne koristi se.
    private static func output(_ json: [String: Any]) throws -> [[String: Any]] {
        guard json["status"] as? String == "completed" else { throw AssistantError.noResult }
        return json["output"] as? [[String: Any]] ?? []
    }

    private static func object(_ text: String?) -> [String: Any]? {
        text.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }
}
