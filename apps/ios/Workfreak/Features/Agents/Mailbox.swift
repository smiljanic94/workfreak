import CryptoKit
import Foundation

/// Ključevi jednog sandučeta, izvedeni iz tajne sa QR koda. Računar ih računa istim pravilima (docs/mailbox.md),
/// pa svaka izmena ovde traži i izmenu u `mcp/src/crypto.js`.
struct MailboxKeys {
    private static let prefix = "workfreak-mailbox/1"
    private static let block = 4096

    let id: String
    let token: String
    private let snapshotKey: SymmetricKey
    private let changeKey: SymmetricKey

    init?(secret: Data) {
        guard secret.count == 32 else { return nil }
        func derive(_ name: String, _ length: Int) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), info: Data("\(Self.prefix)/\(name)".utf8), outputByteCount: length)
        }
        func text(_ key: SymmetricKey) -> String { Base64URL.encode(key.withUnsafeBytes { Data($0) }) }
        id = text(derive("id", 16))
        token = text(derive("token", 32))
        snapshotKey = derive("snapshot-key", 32)
        changeKey = derive("change-key", 32)
    }

    func sealSnapshot(_ json: Data) throws -> Data {
        // Dopuna razmacima: dužina zapisa ne odaje koliko je obroka upisano.
        let blocks = max(1, (json.count + Self.block - 1) / Self.block)
        let padded = json + Data(repeating: 0x20, count: blocks * Self.block - json.count)
        let box = try AES.GCM.seal(padded, using: snapshotKey, authenticating: Data("\(Self.prefix)/snapshot/\(id)".utf8))
        guard let combined = box.combined else { throw CryptoKitError.incorrectParameterSize }
        return Data([1]) + combined
    }

    func openSnapshot(_ sealed: Data) throws -> Data {
        try open(sealed, key: snapshotKey, label: "\(Self.prefix)/snapshot/\(id)")
    }

    func openChange(_ sealed: Data, id change: String) throws -> Data {
        try open(sealed, key: changeKey, label: "\(Self.prefix)/change/\(id)/\(change)")
    }

    private func open(_ sealed: Data, key: SymmetricKey, label: String) throws -> Data {
        guard sealed.first == 1 else { throw CryptoKitError.incorrectParameterSize }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: sealed.dropFirst()), using: key, authenticating: Data(label.utf8))
    }
}

enum Base64URL {
    static func encode(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func decode(_ text: String) -> Data? {
        let clean = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: clean + String(repeating: "=", count: (4 - clean.count % 4) % 4))
    }
}

/// Ono što piše u QR kodu: `workfreak-pair:1:<tajna>:<ime računara>`.
struct PairingCode: Equatable {
    let secret: Data
    let computer: String

    init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", maxSplits: 3, omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "workfreak-pair", parts[1] == "1",
              let secret = Base64URL.decode(String(parts[2])), secret.count == 32 else { return nil }
        self.secret = secret
        computer = SharedMeal.clean(String(parts[3]).removingPercentEncoding ?? "", limit: 40) ?? "Mac"
    }
}

// MARK: Sadržaj

struct SharedMeal: Codable, Equatable {
    var id: String
    var time: String
    var name: String
    var kcal: Int
    var protein: Int
    var carbs: Int
    var fat: Int

    enum CodingKeys: String, CodingKey {
        case id, time, name, kcal, protein = "protein_g", carbs = "carbs_g", fat = "fat_g"
    }

    static let limits = (kcal: 0...5000, protein: 0...500, carbs: 0...1000, fat: 0...500)

    /// Ime u jednom redu, bez nevidljivih znakova. `nil` kad od njega ništa ne ostane ili je predugačko.
    static func clean(_ text: String, limit: Int = 80) -> String? {
        let bad = CharacterSet.controlCharacters.union(.newlines)
        let line = String(text.unicodeScalars.map { bad.contains($0) ? " " : Character($0) })
            .split(separator: " ").joined(separator: " ")
        return line.isEmpty || line.count > limit ? nil : line
    }
}

struct SharedSnapshot: Codable, Equatable {
    struct Goals: Codable, Equatable {
        var kcal: Int
        var protein: Int
        enum CodingKeys: String, CodingKey { case kcal, protein = "protein_g" }
    }

    struct Item: Codable, Equatable {
        var id: String, name: String, prescription: String, load: String
        var done: Int, total: Int
        enum CodingKeys: String, CodingKey { case id, name, prescription, load, done = "sets_done", total = "sets_total" }
    }

    struct Training: Codable, Equatable {
        var name: String
        var exercises: [Item]
    }

    struct Health: Codable, Equatable {
        var steps: Int?
        var sleep: Double?
        var weight: Double?
        enum CodingKeys: String, CodingKey { case steps, sleep = "sleep_h", weight = "weight_kg" }
        var isEmpty: Bool { steps == nil && sleep == nil && weight == nil }
    }

    struct Day: Codable, Equatable {
        var date: String
        var meals: [SharedMeal] = []
        var training: Training?
        var health: Health?
    }

    var madeAt: Date
    var timeZone: String
    var readOnly: Bool
    var goals: Goals
    var notes: [String]
    /// Od najstarijeg.
    var days: [Day]

    enum CodingKeys: String, CodingKey {
        case madeAt = "made_at", timeZone = "time_zone", readOnly = "read_only", goals, notes, days
    }

    /// Server prima najviše 1 MB, pa preveliki presek gubi najstarije dane.
    func json(limit: Int = 1_000_000) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var copy = self
        var data = try encoder.encode(copy)
        while data.count > limit, !copy.days.isEmpty {
            copy.days.removeFirst(max(1, copy.days.count / 10))
            data = try encoder.encode(copy)
        }
        return data
    }
}

/// Izmena sa računara, već proverena: šta je izvan granica ovde ne može da nastane.
struct AgentChange: Decodable, Equatable {
    struct Fields: Equatable {
        var name: String?, time: String?
        var kcal: Int?, protein: Int?, carbs: Int?, fat: Int?
    }

    enum Action: Equatable {
        case logMeal(date: String, SharedMeal)
        case updateMeal(id: String, Fields)
        case deleteMeal(id: String)
        case logSets(date: String, exercise: String, done: Int)
    }

    let madeAt: Date
    let agent: String
    let action: Action

    private enum Keys: String, CodingKey {
        case madeAt = "made_at", agent, action, date, meal, mealID = "meal_id", fields, exercise = "exercise_id", done = "sets_done"
    }

    static func parse(_ json: Data) throws -> AgentChange { try JSONDecoder().decode(AgentChange.self, from: json) }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        func fail(_ key: Keys) -> DecodingError { .dataCorruptedError(forKey: key, in: box, debugDescription: key.rawValue) }
        func id(_ key: Keys) throws -> String {
            let text = try box.decode(String.self, forKey: key)
            guard (1...200).contains(text.count) else { throw fail(key) }
            return text
        }
        // Node šalje i hiljaditi deo sekunde.
        let stamp = try box.decode(String.self, forKey: .madeAt)
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let made = precise.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp) else { throw fail(.madeAt) }
        madeAt = made
        agent = SharedMeal.clean(try box.decodeIfPresent(String.self, forKey: .agent) ?? "", limit: 40) ?? "Agent"

        switch try box.decode(String.self, forKey: .action) {
        case "log_meal":
            let meal = try box.decode(SharedMeal.self, forKey: .meal)
            let fields = try Self.check(.init(name: meal.name, time: meal.time, kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat), fail(.meal))
            guard (1...64).contains(meal.id.count), let name = fields.name else { throw fail(.meal) }
            action = .logMeal(date: try box.decode(String.self, forKey: .date), SharedMeal(id: meal.id, time: meal.time, name: name, kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat))
        case "update_meal":
            let part = try box.nestedContainer(keyedBy: SharedMeal.CodingKeys.self, forKey: .fields)
            let fields = Fields(
                name: try part.decodeIfPresent(String.self, forKey: .name), time: try part.decodeIfPresent(String.self, forKey: .time),
                kcal: try part.decodeIfPresent(Int.self, forKey: .kcal), protein: try part.decodeIfPresent(Int.self, forKey: .protein),
                carbs: try part.decodeIfPresent(Int.self, forKey: .carbs), fat: try part.decodeIfPresent(Int.self, forKey: .fat)
            )
            guard fields != Fields() else { throw fail(.fields) }
            action = .updateMeal(id: try id(.mealID), try Self.check(fields, fail(.fields)))
        case "delete_meal":
            action = .deleteMeal(id: try id(.mealID))
        case "log_sets":
            let done = try box.decode(Int.self, forKey: .done)
            guard (0...20).contains(done) else { throw fail(.done) }
            action = .logSets(date: try box.decode(String.self, forKey: .date), exercise: try id(.exercise), done: done)
        default:
            throw fail(.action)
        }
    }

    private static func check(_ fields: Fields, _ error: DecodingError) throws -> Fields {
        var result = fields
        if let name = fields.name {
            guard let clean = SharedMeal.clean(name) else { throw error }
            result.name = clean
        }
        let limits = SharedMeal.limits
        guard fields.time.map({ Clock.minutes($0) != nil }) ?? true,
              fields.kcal.map(limits.kcal.contains) ?? true, fields.protein.map(limits.protein.contains) ?? true,
              fields.carbs.map(limits.carbs.contains) ?? true, fields.fat.map(limits.fat.contains) ?? true
        else { throw error }
        return result
    }
}

/// Datum `2026-03-10` i vreme `09:10`, u vremenskoj zoni telefona i uvek u gregorijanskom kalendaru.
enum Clock {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func date(_ value: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: value)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func time(_ value: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: value)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    static func minutes(_ text: String) -> Int? {
        guard text.wholeMatch(of: /([01][0-9]|2[0-3]):[0-5][0-9]/) != nil else { return nil }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        return parts[0] * 60 + parts[1]
    }

    /// Početak dana. `nil` za datum koji ne postoji, na primer 30. februar.
    static func day(_ text: String) -> Date? {
        guard text.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil else { return nil }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard let found = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])), date(found) == text else { return nil }
        return calendar.startOfDay(for: found)
    }

    static func moment(_ day: Date, _ time: String) -> Date? {
        minutes(time).flatMap { calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: day) }
    }
}

// MARK: Server

/// Telefonova strana sandučeta na serveru. Kroz mrežu ide samo zaključan zapis.
struct MailboxServer {
    enum Problem: Error {
        /// Sandučeta više nema: računar je prekinuo vezu, ili se telefon dugo nije javio.
        case gone
        case offline
        case refused(status: Int, message: String?)
    }

    struct Waiting: Decodable {
        struct Change: Decodable { var id: String, data: Data }
        var changes: [Change]
    }

    let base: URL
    let token: String

    /// Preusmeren zahtev bi odneo token na drugu adresu.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    /// Otvara sanduče. Član samo dokazuje da sme; server ne pamti čije je.
    func open(member: String) async throws {
        try await call("POST", "", token: member, body: ["token": token])
    }

    func read() async throws -> Waiting {
        try JSONDecoder().decode(Waiting.self, from: await call("GET", "", token: token))
    }

    func save(_ sealed: Data, revision: Int, applied: [String]) async throws {
        try await call("PUT", "/snapshot", token: token, body: ["data": sealed.base64EncodedString(), "revision": revision, "applied": applied])
    }

    func delete() async throws {
        do { try await call("DELETE", "", token: token) } catch Problem.gone {}
    }

    @discardableResult
    private func call(_ method: String, _ path: String, token: String, body: [String: Any]? = nil) async throws -> Data {
        var request = URLRequest(url: base.appendingPathComponent("v1/mailbox" + path))
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "content-type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        guard let (data, response) = try? await Self.session.data(for: request) else { throw Problem.offline }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let error = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? [String: Any]
            // I hosting ume da vrati 404 dok server ne radi; samo naš odgovor znači da sandučeta nema.
            if status == 404, error?["type"] as? String == "not_found_error" { throw Problem.gone }
            throw Problem.refused(status: status, message: error?["message"] as? String)
        }
        return data
    }
}
