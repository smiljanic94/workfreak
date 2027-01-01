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

    /// Mila: u prvom pokretanju bira da zadrži težinu, pa nema ni ciljne težine ni roka.
    func testKeepWeight() throws {
        try open("mila")
        tap(button("Dalje"))
        see(button("Kraći rok"), "rok uz mršavljenje")
        tap(button("Da zadržim težinu"))
        XCTAssertTrue(button("Kraći rok").waitForNonExistence(timeout: 5))
        shot("keep weight")
        for _ in 0..<2 { tap(button("Dalje")) }
        let skip = button("Nastavi bez asistenta, sa ručnim unosom")
        reach(skip)
        tap(skip)
        tap(button("Nalog"))
        see(any(containing: t("čuvam {1} kg", "80")), "težina koja se čuva, u Nalogu")
    }

    /// Claire: cilj je dostignut, pa ekran to kaže i nudi da se težina zadrži. Izbor preživi ponovno pokretanje.
    func testGoalReached() throws {
        try open("claire")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Cilj i plan"))).firstMatch
        tap(button("Nalog"))
        tap(row)
        shot("goal reached")
        let keep = button("Zadrži ovu težinu")
        reach(keep)
        tap(keep)
        XCTAssertTrue(button("Kraći rok").waitForNonExistence(timeout: 5))
        shot("keeping")
        // Predomisli se: vraćaju se i cilj i stari plan, pa je cilj opet dostignut.
        tap(button("Da smršam"))
        see(any(containing: t("Cilj je dostignut. Manjka više nema, sada se težina čuva.")), "dostignut cilj posle povratka")
        reach(keep)
        tap(keep)
        reopen()
        tap(button("Nalog"))
        see(any(containing: t("čuvam {1} kg", "61,8")), "težina koja se čuva, posle ponovnog pokretanja")
        // Dostignut cilj koji je ispod zdrave težine i dalje nosi upozorenje, i ne nudi da se ta težina zadrži.
        try open("claire", profile: ["weight": 49.8, "target": 50, "startWeight": 58, "height": 170])
        tap(button("Nalog"))
        tap(row)
        see(any(containing: t("Cilj je ispod zdrave težine za tvoju visinu. Podigni ga.")), "upozorenje na premalu težinu")
        XCTAssertFalse(keep.exists)
        shot("too light")
    }

    /// Ana: vreme se ne pretpostavlja dok ga ne unese, a uneto ostaje.
    func testDayPlan() throws {
        try open("ana")
        tap(button("Raspored"))
        let wake = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Ustajanje"))).firstMatch
        see(wake, "pločica za ustajanje")
        XCTAssertTrue(wake.label.contains(t("izaberi")), wake.label)
        tap(wake)
        tap(button("Kasnije ustajanje"))
        tap(button("Kasnije ustajanje"))
        tap(button("uveče"))
        tap(button("Zatvori"))
        see(any(containing: "07:15"), "uneto vreme")
        reopen()
        tap(button("Raspored"))
        see(any(containing: "07:15"), "vreme posle ponovnog pokretanja")
        see(any(containing: t("uveče")), "vreme treninga posle ponovnog pokretanja")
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
        let done = like("Urađeno {1} od {2} serija", "1")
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

    /// Emma: njen rok traži premalo, pa plan stoji na granici dok ne potvrdi da je prati lekar. Potvrda ostaje i može da se povuče.
    func testDoctor() throws {
        try open("emma")
        let tile = any(suffix: t("kcal na dan treninga"))
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Cilj i plan"))).firstMatch
        let confirm = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", t("Radim ovo uz lekara"))).firstMatch
        func flip() {
            reach(confirm)
            // Prekidač je na desnoj ivici reda.
            confirm.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        tap(button("Nalog"))
        see(tile, "kalorije u Nalogu")
        XCTAssertTrue(tile.label.hasPrefix("1,400"), tile.label)
        tap(row)
        reach(confirm)
        see(any(containing: "1,200"), "granica bez lekara")
        shot("held")
        flip()
        shot("confirmed")
        reopen()
        tap(button("Nalog"))
        see(tile, "kalorije posle potvrde")
        XCTAssertFalse(tile.label.hasPrefix("1,400"), tile.label)
        tap(row)
        flip()
        app.navigationBars.buttons.firstMatch.tap()
        see(tile, "kalorije posle povlačenja")
        XCTAssertTrue(tile.label.hasPrefix("1,400"), tile.label)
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

    /// Asistent zna da Marko čuva težinu i kad ustaje i trenira. Kod Klausa na zahtev pređe na čuvanje težine.
    func testAssistantKnowsPlan() throws {
        try open("marko")
        openChat()
        send("#rules")
        see(any(containing: "Korisnik čuva težinu oko 81"), "cilj u uputstvu asistentu")
        see(any(containing: "Ustaje u 07:00"), "vreme ustajanja u uputstvu")
        see(any(containing: "Trenira posle posla"), "vreme treninga u uputstvu")
        XCTAssertFalse(any(containing: "skida kilažu").exists)
        shot("rules")
        try open("klaus")
        openChat()
        send("#keep")
        see(any(prefix: t("Čuvam {1} kg · {2} kcal", "126,5", "").components(separatedBy: " · ")[0]), "kartica o čuvanju težine")
        shot("keep card")
        // Navedena težina važi umesto sadašnje, a nova ciljna težina ne vraća na mršavljenje.
        for (word, kg) in [("#keep 120", "120,0"), ("#target 122", "122,0"), ("#keep", "126,5")] {
            send(word)
            see(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", t("Čuvam {1} kg · {2} kcal", kg, "").components(separatedBy: " · ")[0])).element(boundBy: 0), word)
        }
        button("Zatvori asistenta").tap()
        tap(button("Nalog"))
        see(any(containing: t("čuvam {1} kg", "126,5")), "težina koja se čuva, u Nalogu")
    }

    /// Marko: podsetnici su pitanja sa dugmadima, a odgovor menja današnji trening i sutrašnje pitanje.
    func testReminders() throws {
        try open("marko")
        openChat()
        send("#reminders")
        see(any(containing: "+1 07:30 Kako si jutros?"), "jutarnje pitanje pola sata posle ustajanja")
        see(any(containing: "[Odlično/Normalno/Umorno]"), "dugmad jutarnjeg pitanja")
        see(any(containing: "[Slikaj/Napiši/Još ništa]"), "dugmad pitanja o obroku")
        shot("reminders")
        XCTAssertFalse(any(containing: "Juče je bilo teško").exists)
        send("#answer morning.low")
        see(any(containing: "Answered morning.low"), "odgovor na jutarnje pitanje")
        send("#answer evening.hard")
        see(any(containing: "Answered evening.hard"), "odgovor na večernje pitanje")
        send("#reminders")
        see(any(containing: "Juče je bilo teško"), "sutrašnje pitanje posle teškog dana")
        button("Zatvori asistenta").tap()
        tap(button("Trening"))
        let low = any("Energija danas: malo energije")
        see(low, "izbor energije na stranici Trening")
        XCTAssertTrue(low.isSelected, "„Umorno“ nije izabralo lakši trening.")
        shot("tired")
        // Mesta na koja vode dugmad „Upiši“ i „Napiši“.
        app.open(URL(string: "workfreak://meal")!)
        see(app.textFields.firstMatch, "ručni unos sa obaveštenja")
        shot("from meal reminder")
        app.open(URL(string: "workfreak://write")!)
        see(app.keyboards.firstMatch, "razgovor spreman za kucanje sa obaveštenja")
        shot("write from reminder")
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

    /// Marko: tri znaka veza otvaraju karticu, linija dana vodi kroz događaje, a kockica sna se otvara u tri koraka.
    func testHomeDepth() throws {
        try open("marko")
        let intake = like("Uneto {1} od {2} kcal. Prikaži detalje.")
        see(intake, "početna")
        let sleepTile = any(prefix: t("San") + ": 7")
        see(sleepTile, "san iz Apple Health-a", timeout: 30)

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Veze") + ". ")).firstMatch)
        see(any(prefix: t("Apple Health") + ": " + t("povezano")), "Apple Health među vezama")
        see(any(prefix: t("Asistent") + ": " + t("povezano")), "asistent među vezama")
        shot("links")
        tap(button("Zatvori"))
        sleep(1)

        tap(intake)
        see(any(containing: "Piletina, pirinač i salata"), "poslednji obrok na liniji dana")
        tap(button("Prethodni događaj"))
        see(any(containing: "Ovsena kaša i banana"), "prethodni događaj na liniji dana")
        shot("day line")
        tap(button("Zatvori"))
        sleep(1)

        tap(sleepTile)
        tap(button("4 nedelje"))
        see(any(prefix: t("Prosek 4 ned.") + ", 7"), "prosek sna za četiri nedelje")
        shot("sleep, 4 weeks")
        tap(button("7 dana"))
        tap(app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ AND label CONTAINS %@", " h", ": ")).element(boundBy: 2))
        see(any(prefix: t("Buđenje") + ", 06:34"), "buđenje izabrane noći")
        shot("sleep, one night")
    }

    /// Emma: težina prema planu, nedelju po nedelju. Bez sata kockice sna i pulsa to kažu, umesto da ćute.
    func testWeightPlan() throws {
        try open("emma", profile: ["started": 21, "startWeight": 60])
        see(like("Uneto {1} od {2} kcal. Prikaži detalje."), "početna")
        see(any(t("{1}: –. Sat nije povezan. Otvori veze.", t("San"))), "kockica sna bez sata", timeout: 30)
        tap(any(prefix: t("Težina") + ": "))
        tap(button("Plan"))
        see(any(prefix: t("Nedelja") + ", " + t("{1} od {2}", "4", "8")), "nedelja plana")
        shot("weight plan")
        tap(app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", t("plan {1} kg", "52.0"))).firstMatch)
        see(any(prefix: t("Od danas") + ", "), "plan za poslednju nedelju")
        shot("weight plan, last week")
    }

    /// Nikola u 1 ujutru: sinoćni trening ostaje na liniji dana, jer dan traje do 04:00.
    func testLineAfterMidnight() throws {
        try open("nikola", hour: 1)
        see(like("Uneto {1} od {2} kcal. Prikaži detalje."), "početna")
        let line = NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", t("Linija dana"), " " + t("Trening"))
        see(app.descendants(matching: .any).matching(line).firstMatch, "sinoćni trening na liniji dana posle ponoći", timeout: 30)
        shot("day line after midnight")
    }

    /// Nikola: svaka kartica sa početne stoji ispod zaglavlja i iznad donje trake, i kad je viša od mesta koje ima.
    func testCardsFit() throws {
        try open("nikola")
        let intake = like("Uneto {1} od {2} kcal. Prikaži detalje.")
        see(intake, "početna")
        let top = button("Nalog").frame.maxY, bottom = button("Raspored").frame.minY
        let card = app.descendants(matching: .any).matching(identifier: "detail.card").firstMatch
        func fits(_ what: String, file: StaticString = #filePath, line: UInt = #line) {
            see(card, what, file: file, line: line)
            // Kartica još raste.
            sleep(1)
            XCTAssertGreaterThanOrEqual(card.frame.minY, top - 1, "\(what): kartica je pod zaglavljem", file: file, line: line)
            XCTAssertLessThanOrEqual(card.frame.maxY, bottom + 1, "\(what): kartica prelazi preko donje trake", file: file, line: line)
            let close = button("Zatvori")
            XCTAssertTrue(close.exists && close.frame.minY >= top - 1 && close.frame.maxY <= bottom + 1, "\(what): dugme za zatvaranje nije na ekranu", file: file, line: line)
            shot(what)
        }
        func close() {
            tap(button("Zatvori"))
            XCTAssertTrue(card.waitForNonExistence(timeout: 5), "kartica se nije zatvorila")
        }

        tap(intake)
        fits("fit, intake")
        // Sa objašnjenjem je ova kartica najviša na početnoj.
        tap(button("Šta je ovaj podatak"))
        fits("fit, intake with info")
        close()
        for title in ["Težina", "Puls u mirovanju", "San", "Šetnja"] {
            tap(any(prefix: t(title) + ": "))
            fits("fit, " + title)
            close()
        }
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t("Veze") + ". ")).firstMatch)
        fits("fit, links")
        close()
    }

    /// Sofia: držanje AI dugmeta razvija načine pod prstom, klizanje do tastature otvara kucanje,
    /// a zatvaranje sklanja tastaturu zajedno sa razgovorom.
    func testAssistantButton() throws {
        try open("sofia")
        let main = button("Asistent")
        XCTAssertTrue(main.waitForExistence(timeout: 10))
        // Načini stoje levo od dugmeta: glas je prvi, tastatura druga.
        let finger = main.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        finger.press(forDuration: 0.7, thenDragTo: main.coordinate(withNormalizedOffset: CGVector(dx: -1.7, dy: 0.5)))
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN {49, 52}", t("Poruka"))).firstMatch
        see(field, "polje za kucanje posle klizanja do tastature")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "tastatura se nije podigla")
        shot("assistant, typing from hold")

        // Zatvaranje dugmetom pored polja: tastatura mora da ode odmah, sa razgovorom.
        let closes = app.buttons.matching(NSPredicate(format: "label == %@", t("Zatvori asistenta")))
        let cross = closes.allElementsBoundByIndex.min { $0.frame.width < $1.frame.width }
        try XCTUnwrap(cross, "nema dugmeta za zatvaranje").tap()
        keyboardLeaves("posle dugmeta za zatvaranje")
        see(button("Asistent"), "donja traka posle zatvaranja")

        // Isto i kad se zatvori dodirom na stranicu koja viri iznad razgovora.
        finger.press(forDuration: 0.7, thenDragTo: main.coordinate(withNormalizedOffset: CGVector(dx: -1.7, dy: 0.5)))
        see(field, "polje za kucanje drugi put")
        // Stranica se spušta na svoje mesto tek kad se tastatura podigne.
        Thread.sleep(forTimeInterval: 1.2)
        let peek = try XCTUnwrap(closes.allElementsBoundByIndex.max { $0.frame.width < $1.frame.width }, "stranica ne viri")
        peek.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: peek.frame.height - 14)).tap()
        keyboardLeaves("posle dodira na stranicu")
        see(button("Asistent"), "donja traka posle zatvaranja")

        // Dodir i dalje razvija načine, a drugi dodir ih sklapa.
        tap(button("Asistent"))
        see(button("Govori asistentu"), "načini posle dodira")
        tap(button("Zatvori načine"))
        XCTAssertTrue(button("Govori asistentu").waitForNonExistence(timeout: 3), "načini se nisu sklopili")
    }

    /// Sklonjena tastatura ume da ostane u stablu, ispod ekrana; gleda se da li je još na njemu.
    private func keyboardLeaves(_ when: String, file: StaticString = #filePath, line: UInt = #line) {
        let keyboard = app.keyboards.firstMatch
        let gone = NSPredicate { _, _ in !(keyboard.exists && keyboard.frame.minY < self.app.frame.maxY) }
        let waited = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)], timeout: 3)
        XCTAssertEqual(waited, .completed, "tastatura je ostala \(when)", file: file, line: line)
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
