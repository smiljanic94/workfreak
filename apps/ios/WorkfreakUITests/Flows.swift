import XCTest

/// Tokovi koji nikad ne smeju da se pokvare. Svaki kreće od svog probnog korisnika i ne zavisi od ostalih.
/// Šta se očekuje, na engleskom: docs/testing.md.
final class Flows: Lab {
    /// Mila: četiri koraka bez ijedne dozvole i bez asistenta, i ništa se ne vraća posle ponovnog pokretanja.
    func testFirstSetup() throws {
        try open("mila")
        for _ in 0..<3 { tap(button("Dalje")) }
        let skip = button("Nastavi bez asistenta, sa ručnim unosom")
        reach(skip)
        tap(skip)
        see(any(prefix: t("Uneto {1} od {2} kcal. Prikaži detalje.", "0", "2.200")), "plan na početnoj")
        reopen()
        see(any(t("Uneto {1} od {2} kcal. Prikaži detalje.", "0", "2.200")), "plan posle ponovnog pokretanja")
        XCTAssertFalse(button("Dalje").exists)
    }

    /// Emma: ručni unos, izmena i brisanje obroka. Unos preživi ponovno pokretanje.
    func testMeal() throws {
        try open("emma")
        tap(button("Obrok"))
        addMeal("Chicken wrap", "455")
        let row = any(t("{1}, {2} kcal. Izmeni.", "Chicken wrap", "455"))
        see(row, "upisan obrok")
        reopen()
        tap(button("Obrok"))
        see(row, "obrok posle ponovnog pokretanja")
        row.tap()
        let remove = button("Obriši obrok")
        reach(remove)
        tap(remove)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    /// Sofía: serija se upiše i ostane.
    func testTrainingSet() throws {
        try open("sofia")
        tap(button("Trening"))
        tap(button("Upiši seriju {1}", "1"))
        let done = any(prefix: t("Urađeno {1} od {2} serija").replacingOccurrences(of: "{1}", with: "1").components(separatedBy: "{2}")[0])
        see(done, "jedna urađena serija")
        reopen()
        tap(button("Trening"))
        see(done, "serija posle ponovnog pokretanja")
    }

    /// Claire: obrok za juče ide na juče, a današnji dan se ne menja.
    func testPastDay() throws {
        try open("claire")
        tap(button("Obrok"))
        let days = dayButtons
        XCTAssertEqual(days.count, 8)
        days.element(boundBy: 6).tap()
        addMeal("Soupe d'hier", "333")
        let row = any(t("{1}, {2} kcal. Izmeni.", "Soupe d'hier", "333"))
        see(row, "obrok na jučerašnjem danu")
        days.element(boundBy: 7).tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "Jučerašnji obrok se vidi i danas.")
    }

    /// Klaus: kraći rok smanjuje dnevne kalorije.
    func testGoal() throws {
        try open("klaus")
        tap(button("Nalog"))
        let tile = any(suffix: t("kcal na dan treninga"))
        see(tile, "kalorije u Nalogu")
        let before = tile.label
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Cilj i plan"))).firstMatch)
        let shorter = button("Kraći rok")
        reach(shorter)
        for _ in 0..<10 { shorter.tap() }
        app.navigationBars.buttons.firstMatch.tap()
        see(tile, "kalorije u Nalogu")
        XCTAssertNotEqual(tile.label, before)
    }

    /// Claire: „Obriši sve podatke“ vraća prvo pokretanje i ništa ne ostaje.
    func testErase() throws {
        try open("claire")
        tap(button("Nalog"))
        let erase = button("Obriši sve podatke")
        reach(erase)
        tap(erase)
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", t("Obriši sve podatke")))
        XCTAssertTrue(app.staticTexts[t("Obrisati sve što Workfreak zna o tebi?")].waitForExistence(timeout: 5))
        confirm.element(boundBy: confirm.count - 1).tap()
        // Posle brisanja važi jezik telefona.
        try speak("en")
        see(button("Dalje"), "prvo pokretanje", timeout: 15)
        reopen()
        see(button("Dalje"), "prvo pokretanje posle ponovnog pokretanja", timeout: 15)
    }

    /// Sofía: obrok kroz razgovor, i greška servera koja se vidi umesto da se izgubi.
    func testChat() throws {
        try open("sofia")
        openChat()
        send("#meal")
        see(any(prefix: "Test omelet"), "kartica obroka u razgovoru")
        send("#error")
        see(any(containing: "529"), "poruka o grešci")
        button("Zatvori asistenta").tap()
        tap(button("Obrok"))
        see(any(t("{1}, {2} kcal. Izmeni.", "Test omelet", "420")), "obrok iz razgovora na stranici Obrok")
    }

    /// Ana u 1 ujutru: obrok pripada danu koji se još nije završio, jer dan ishrane traje do 04:00.
    func testAfterMidnight() throws {
        try open("ana", hour: 1)
        tap(button("Obrok"))
        see(any(prefix: "Čorba i hleb"), "sinoćni obrok u danu koji traje")
        addMeal("Banana", "105")
        see(any(t("{1}, {2} kcal. Izmeni.", "Banana", "105")), "obrok posle ponoći")
        see(any(prefix: "Čorba i hleb"), "sinoćni obrok uz novi")
    }

    // MARK: Koraci

    private func addMeal(_ name: String, _ kcal: String) {
        tap(button("Unesi ručno"))
        let fields = app.textFields
        XCTAssertTrue(fields.firstMatch.waitForExistence(timeout: 5))
        fields.element(boundBy: 0).tap()
        fields.element(boundBy: 0).typeText(name)
        fields.element(boundBy: 1).tap()
        fields.element(boundBy: 1).typeText(kcal)
        // Broj u dugmetu je onaj koji će biti sačuvan.
        tap(app.buttons[t("Sačuvaj ") + kcal + " kcal"])
    }
}
