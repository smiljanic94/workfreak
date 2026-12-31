#if DEBUG
import Foundation

/// Odgovara umesto Claude-a dok je u aplikaciji probni korisnik. Zahtev prolazi kroz ceo pravi put, a u mrežu ne izlazi.
///
/// Prepoznaje nekoliko reči u poslednjoj poruci, na bilo kom jeziku aplikacije:
/// `#meal` upisuje obrok, `#suggest` nudi obrok, `#week` pokazuje nedelju, `#error` vraća grešku servera,
/// `#keep` prelazi na čuvanje težine, `#keep 120` na čuvanje baš te, `#target 122` menja samo ciljnu težinu, `#rules` vraća šta asistentu piše o cilju i danu, `#history` pregled četiri nedelje, `#long` vraća dug odgovor,
/// `#reminders` raspored podsetnika, a `#answer morning.low` odgovara na jedan kao dugme na obaveštenju. Na ostalo odgovara jednom rečenicom.
final class TestAssistant: URLProtocol {
    /// Probni ključ znači da ni jedan zahtev ne sme do prave firme, ni posle ponovnog pokretanja.
    private static var active: Bool { KeychainStore.ownKey?.key == "probni-kljuc" }

    static var configuration: URLSessionConfiguration {
        let setup = URLSessionConfiguration.default
        setup.protocolClasses = [TestAssistant.self] + (setup.protocolClasses ?? [])
        return setup
    }

    override class func canInit(with request: URLRequest) -> Bool { active }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let body = Self.body(request)
        let (status, json) = Self.answer(body)
        guard let url = request.url,
              let data = try? JSONSerialization.data(withJSONObject: json),
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["content-type": "application/json"])
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// Telo ovde stiže kao tok.
    private static func body(_ request: URLRequest) -> [String: Any] {
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 65536)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                data.append(buffer, count: count)
            }
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func answer(_ body: [String: Any]) -> (Int, [String: Any]) {
        if let format = (body["output_config"] as? [String: Any])?["format"] as? [String: Any], let schema = format["schema"] as? [String: Any] {
            let text = (try? JSONSerialization.data(withJSONObject: sample(schema))).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            return (200, reply(text))
        }
        let last = (body["messages"] as? [[String: Any]])?.last?["content"] as? [[String: Any]] ?? []
        if last.contains(where: { $0["type"] as? String == "tool_result" }) { return (200, reply("OK. (test)")) }
        let text = last.compactMap { $0["text"] as? String }.joined(separator: " ")
        let meal: [String: Any] = ["name": "Test omelet", "kcal": 420, "protein_g": 32, "carbs_g": 12, "fat_g": 26]
        if text.contains("#error") { return (529, ["error": ["type": "overloaded_error", "message": "Overloaded (test)"]]) }
        if text.contains("#meal") { return (200, call("upisi_obrok", meal)) }
        if text.contains("#suggest") { return (200, call("predlozi_obrok", meal)) }
        if text.contains("#week") { return (200, call("prikazi_nedelju", [:])) }
        if text.contains("#keep") { return (200, call("postavi_profil", (["cilj": "odrzi"] as [String: Any]).merging(target(text)) { old, _ in old })) }
        if text.contains("#target") { return (200, call("postavi_profil", target(text))) }
        if text.contains("#rules") { return (200, reply(rules(body["system"]))) }
        if text.contains("#history") { return (200, reply(history(body["system"]))) }
        if text.contains("#reminders") { return (200, reply(DispatchQueue.main.sync { MainActor.assumeIsolated { Reminders.preview() } })) }
        if let action = text.components(separatedBy: "#answer ").dropFirst().first?.split(separator: " ").first {
            Task { @MainActor in await ReminderAnswers.handle(String(action), from: .init(day: Date.now.timeIntervalSince1970)) }
            return (200, reply("Answered \(action)."))
        }
        if text.contains("#long") { return (200, reply(Array(repeating: "Test answer that runs over several lines.", count: 30).joined(separator: " "))) }
        return (200, reply("Test answer."))
    }

    /// Broj iz poruke, kao ciljna težina.
    private static func target(_ text: String) -> [String: Any] {
        text.split(separator: " ").compactMap { Double($0) }.last.map { ["ciljna_tezina_kg": $0] } ?? [:]
    }

    private static func plain(_ system: Any?) -> String {
        system as? String ?? (system as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    /// Redovi o prošlim nedeljama, tačno onako kako ih asistent dobija.
    private static func history(_ system: Any?) -> String {
        let lines = plain(system).components(separatedBy: "\n").drop { !$0.hasPrefix("Pregled poslednje četiri nedelje") }
        let starts = ["Pregled", "Od 20", "Prosečan unos", "Težina po", "Kuda ide težina", "Vežbe koje stoje"]
        let mine = lines.prefix { line in starts.contains { line.hasPrefix($0) } }
        return mine.isEmpty ? "No history." : mine.joined(separator: "\n")
    }

    private static func rules(_ system: Any?) -> String {
        let text = plain(system)
        let words = ["Korisnik čuva", "Korisnik skida", "ustaje", "Ustaje", "trenira", "Trenira", "sprinta"]
        return text.replacingOccurrences(of: "\n", with: " ").components(separatedBy: ". ").filter { part in words.contains { part.contains($0) } }.prefix(6).joined(separator: ". ")
    }

    private static func reply(_ text: String) -> [String: Any] {
        ["stop_reason": "end_turn", "content": [["type": "text", "text": text]]]
    }

    private static func call(_ name: String, _ input: [String: Any]) -> [String: Any] {
        ["stop_reason": "tool_use", "content": [["type": "tool_use", "id": "test-\(UUID().uuidString)", "name": name, "input": input] as [String: Any]]]
    }

    /// Najmanji odgovor koji odgovara traženoj šemi.
    private static func sample(_ schema: [String: Any]) -> Any {
        if let options = schema["enum"] as? [Any], let first = options.first { return first }
        switch schema["type"] as? String {
        case "object": return (schema["properties"] as? [String: [String: Any]] ?? [:]).mapValues(sample)
        case "array": return [sample(schema["items"] as? [String: Any] ?? [:])]
        case "integer", "number": return 100
        case "boolean": return true
        default: return "Test"
        }
    }
}
#endif
