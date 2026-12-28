import Foundation

/// Claude, firma Anthropic: Messages API.
struct ClaudeProvider: AssistantProvider {
    let company = AssistantCompany.anthropic
    let model = "claude-sonnet-5-6"
    /// Model razmišlja pre odgovora i to se računa u ovu granicu, pa mala vrednost preseče odgovor.
    private static let maxTokens = 4096
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    func request(key: String) -> URLRequest {
        var request = URLRequest(url: Self.endpoint)
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        return request
    }

    // MARK: Razgovor

    func chatBody(system: String, messages: [AssistantMessage], tools: [AssistantTool]) -> [String: Any] {
        var body = body(system: system, messages: messages)
        if !tools.isEmpty {
            body["tools"] = tools.map { tool -> [String: Any] in
                ["name": tool.name, "description": tool.description, "input_schema": tool.schema]
            }
        }
        return body
    }

    func chatReply(from json: [String: Any]) throws -> AssistantMessage {
        // Prekinut odgovor može da nosi nepotpun poziv alata, pa se ne izvršava.
        guard ["end_turn", "tool_use"].contains(json["stop_reason"] as? String) else {
            throw AssistantError.noResult
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        return AssistantMessage(role: .assistant, parts: blocks.compactMap(Self.part), original: .init(company: company, items: blocks))
    }

    // MARK: Odgovor po šemi

    /// Prinudni izbor alata (`tool_choice`) ovaj model odbija, pa se oblik traži preko `output_config`.
    func formBody(system: String, parts: [AssistantPart], schema: [String: Any]) -> [String: Any] {
        let format: [String: Any] = ["type": "json_schema", "schema": schema]
        var body = body(system: system, messages: [AssistantMessage(role: .user, parts: parts)])
        body["output_config"] = ["effort": "low", "format": format] as [String: Any]
        return body
    }

    func formReply(from json: [String: Any]) throws -> [String: Any] {
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard json["stop_reason"] as? String == "end_turn",
              let text = blocks.last(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let fields = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
            throw AssistantError.noResult
        }
        return fields
    }

    // MARK: Prevod poruka

    private func body(system: String, messages: [AssistantMessage]) -> [String: Any] {
        [
            "model": model,
            "max_tokens": Self.maxTokens,
            "system": system,
            "messages": messages.map { message -> [String: Any] in
                let original = message.original.flatMap { $0.company == company ? $0.items : nil }
                return ["role": message.role.rawValue, "content": original ?? message.parts.map(Self.block)]
            },
        ]
    }

    private static func block(_ part: AssistantPart) -> [String: Any] {
        switch part {
        case .text(let text):
            return ["type": "text", "text": text]
        case .image(let jpeg):
            let source = ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]
            return ["type": "image", "source": source]
        case .toolCall(let id, let name, let input):
            return ["type": "tool_use", "id": id, "name": name, "input": input]
        case .toolResult(let id, let text):
            return ["type": "tool_result", "tool_use_id": id, "content": text]
        }
    }

    /// Razmišljanje i vrste koje aplikacija ne poznaje ostaju samo u `original`.
    private static func part(_ block: [String: Any]) -> AssistantPart? {
        switch block["type"] as? String {
        case "text":
            return .text(block["text"] as? String ?? "")
        case "tool_use":
            guard let id = block["id"] as? String else { return nil }
            return .toolCall(id: id, name: block["name"] as? String ?? "", input: block["input"] as? [String: Any] ?? [:])
        default:
            return nil
        }
    }
}
