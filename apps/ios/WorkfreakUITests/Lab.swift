import XCTest

/// Zajedničko za sve provere: probni korisnik, njegov jezik i sistemski upiti.
///
/// Dugmad se traže po srpskom tekstu iz koda, a `t` ga prevede na jezik korisnika iz istih fajlova koje čita i aplikacija.
/// Zato ista provera radi na svih pet jezika, a pada i kad nekom tekstu nedostaje prevod.
class Lab: XCTestCase {
    static let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    var app = XCUIApplication()
    private(set) var language = "sr"
    private var recording = false
    private var problems = 0
    private var table: [String: String] = [:]

    override func setUp() {
        continueAfterFailure = false
    }

    /// Uz svaku grešku ide slika i sadržaj ekrana.
    override func record(_ issue: XCTIssue) {
        // I samo slikanje ume da prijavi grešku, pa se ovo ne sme zvati iz sebe.
        if !recording {
            recording = true
            problems += 1
            shot("fail \(problems)")
            if app.state == .runningForeground { note("fail \(problems) screen", app.debugDescription) }
            recording = false
        }
        super.record(issue)
    }

    // MARK: Korisnik

    static func userNames() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: ios.appending(path: "TestUsers").path)) ?? []
        return files.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
    }

    /// Pokreće aplikaciju sa probnim korisnikom. Uvek je 15 h, da ishod ne zavisi od toga kada se test pokrene;
    /// `hour` bira drugo doba dana. Vreme se menja pomeranjem vremenske zone, pa minuti ostaju pravi.
    func open(_ user: String, hour: Int = 15, profile: [String: Any] = [:]) throws {
        var text = try String(contentsOf: Self.ios.appending(path: "TestUsers/\(user).json"), encoding: .utf8)
        var values = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        if !profile.isEmpty {
            // Isti korisnik sa drugim brojevima, za jednu proveru.
            values["profile"] = (values["profile"] as? [String: Any] ?? [:]).merging(profile) { _, new in new }
            text = String(decoding: try JSONSerialization.data(withJSONObject: values), as: UTF8.self)
        }
        try speak(values["language"] as? String ?? "sr")
        app = XCUIApplication()
        app.launchEnvironment["WF_USER"] = text
        app.launchEnvironment["TZ"] = Self.zone(hour)
        app.launch()
        waitForSplash()
    }

    /// Ponovo pokreće aplikaciju bez brisanja, kao kad je korisnik zatvori i otvori.
    func reopen() {
        app.terminate()
        app.launchEnvironment["WF_USER"] = nil
        app.launch()
        waitForSplash()
    }

    /// Dok traje uvodni znak, dugmad ispod njega postoje, ali dodir do njih ne stiže.
    private func waitForSplash() {
        let ready = NSPredicate { _, _ in
            let home = self.app.buttons.matching(NSPredicate(format: "label IN %@", ["Danas", "Dalje"].map { self.translated($0) })).firstMatch
            return home.exists && home.isHittable
        }
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: ready, object: nil)], timeout: 20)
    }

    private func translated(_ serbian: String) -> String { table[serbian] ?? serbian }

    /// Zona u kojoj je sada traženi sat. „Etc/GMT“ ima obrnut znak i ide od -14 do 12.
    static func zone(_ hour: Int) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var shift = hour - utc.component(.hour, from: Date())
        if shift > 14 { shift -= 24 }
        if shift < -12 { shift += 24 }
        return shift == 0 ? "UTC" : "Etc/GMT\(shift > 0 ? "-" : "+")\(abs(shift))"
    }

    func speak(_ code: String) throws {
        language = code
        table = [:]
        guard code != "sr" else { return }
        let data = try Data(contentsOf: Self.ios.appending(path: "Common/Lang/lang-\(code).json"))
        table = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    /// Tekst na jeziku korisnika. Vrednosti idu na mesta {1}, {2}…
    func t(_ serbian: String, _ values: String...) -> String {
        var text = serbian
        if language != "sr" {
            guard let found = table[serbian] else {
                XCTFail("Nema prevoda na „\(language)“: \(serbian)")
                return serbian
            }
            text = found
        }
        for (index, value) in values.enumerated() { text = text.replacingOccurrences(of: "{\(index + 1)}", with: value) }
        return text
    }

    /// Srpski tekstovi koji na ovom jeziku glase drugačije: ako se vide na ekranu, prevod nije upotrebljen.
    var untranslated: Set<String> { Set(table.filter { $0.key != $0.value && !$0.key.contains("{") && $0.key.count > 3 }.keys) }

    // MARK: Sistemski upiti

    /// Odobrava Apple Health na listu koji crta drugi proces. Natpisi zavise od verzije iOS-a.
    /// List se pojavi jednom po simulatoru; posle toga odobrenje ostaje i kad se aplikacija instalira ponovo.
    func allowHealth() {
        let pulse = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT label BEGINSWITH %@", t("Puls u mirovanju") + ": ", t("Puls u mirovanju") + ": –")).firstMatch
        let limit = Date().addingTimeInterval(40)
        while Date() < limit {
            // Puls je stigao, pa je dozvola data ranije i list neće doći.
            if pulse.exists { return }
            if approveHealthSheet() { return see(pulse, "puls iz Apple Health-a", timeout: 30) }
            usleep(300_000)
        }
        XCTFail("Ni list za Apple Health ni puls se nisu pojavili.")
    }

    private var healthPlaces: [XCUIElement] { [app, XCUIApplication(bundleIdentifier: "com.apple.HealthPrivacyService")] }

    private func selectAll(in place: XCUIElement) -> XCUIElement {
        place.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Select All' OR label BEGINSWITH 'Turn On All'")).firstMatch
    }

    var healthSheetIsOpen: Bool { healthPlaces.contains { selectAll(in: $0).exists } }

    /// Uključuje sve na otvorenom listu. Vraća `false` ako lista nema.
    func approveHealthSheet() -> Bool {
        for place in healthPlaces {
            let button = selectAll(in: place)
            guard button.exists else { continue }
            button.tap()
            // Na iOS-u 27 je na dnu liste, a ranije na vrhu.
            let allow = place.buttons.matching(NSPredicate(format: "identifier == 'UIA.Health.Allow.Button' OR label == 'Allow'")).firstMatch
            // List se još pomera kad se pojavi, pa se gleda samo gde je dugme, a ne da li može da se dodirne.
            for _ in 0..<8 where !(allow.exists && allow.frame.maxY < app.frame.maxY && allow.frame.minY > 100) { place.swipeUp() }
            sleep(1)
            allow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            // iOS 27 na drugoj strani pita i koliko unazad.
            let whole = place.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'All Recorded Data'")).firstMatch
            if whole.waitForExistence(timeout: 4) {
                whole.tap()
                sleep(1)
                allow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            return true
        }
        return false
    }

    // MARK: Pomoć

    func button(_ serbian: String, _ values: String...) -> XCUIElement {
        var text = t(serbian)
        for (index, value) in values.enumerated() { text = text.replacingOccurrences(of: "{\(index + 1)}", with: value) }
        return app.buttons[text].firstMatch
    }

    func any(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func any(prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Tekst čije vrednosti nisu poznate unapred. Red reči zavisi od jezika, pa na mestu svake vrednosti može da bude bilo šta.
    func like(_ serbian: String, _ values: String...) -> XCUIElement {
        var text = t(serbian)
        for (index, value) in values.enumerated() { text = text.replacingOccurrences(of: "{\(index + 1)}", with: value) }
        for index in 1...4 { text = text.replacingOccurrences(of: "{\(index)}", with: "*") }
        return app.descendants(matching: .any).matching(NSPredicate(format: "label LIKE %@", text)).firstMatch
    }

    func any(suffix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", suffix)).firstMatch
    }

    func any(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Otvara razgovor sa tastaturom.
    func openChat() {
        let main = button("Asistent")
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        main.tap()
        tap(button("Kucaj asistentu"))
    }

    func send(_ text: String) {
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN {49, 52}", t("Poruka"))).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
        // Simulator kucanje iz testa vidi kao spoljnu tastaturu, pa skloni onu na ekranu i vrati je sekund kasnije.
        // „Pošalji“ se tada pomeri, a dodir ode na staro mesto. Čovek koji kuca na telefonu to ne doživi.
        let keyboard = app.keyboards.firstMatch
        let back = NSPredicate { _, _ in keyboard.exists && keyboard.frame.minY < self.app.frame.maxY }
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: back, object: nil)], timeout: 4)
        tap(button("Pošalji"))
    }

    func see(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        guard !element.waitForExistence(timeout: timeout) else { return }
        XCTFail("Ne vidi se: \(what)", file: file, line: line)
    }

    /// Dugmad dana iznad obroka i treninga, od najstarijeg do današnjeg.
    var dayButtons: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "value IN {%@, %@}", t("ima upisa"), t("nema upisa")))
    }

    /// Skroluje dok element ne može da se dodirne.
    func reach(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    /// Dodiruje mesto na ekranu, kao prst. `element.tap()` ume da promaši dugme koje je vidljivo i radi.
    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Nema: \(element)", file: file, line: line)
        guard element.isHittable else { return element.tap() }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    func note(_ name: String, _ text: String) {
        let file = XCTAttachment(string: text)
        file.name = name
        file.lifetime = .keepAlways
        add(file)
    }
}
