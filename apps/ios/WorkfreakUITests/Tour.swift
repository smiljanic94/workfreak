import XCTest

/// Obilazak: jedan korisnik kroz sve glavne ekrane, sa slikom svakog. Ne ocenjuje izgled, to radi čovek;
/// sam prijavljuje samo tekstove koji su ostali na srpskom.
/// Pokreće ga `testlab.py tour`, koji od slika pravi stranicu.
final class Tour: Lab {
    private var left: [String] = []

    func testTour() throws {
        let values = ProcessInfo.processInfo.environment
        guard let user = values["WF_TOUR"], !user.isEmpty else { throw XCTSkip("Pokreće se kroz testlab.py tour.") }
        try open(user, hour: values["WF_HOUR"].flatMap(Int.init) ?? 15)

        if button("Dalje").waitForExistence(timeout: 4) {
            for step in 1...4 {
                look("0\(step) setup")
                if step < 4 { tap(button("Dalje")) }
            }
            let skip = button("Nastavi bez asistenta, sa ručnim unosom")
            reach(skip)
            look("05 setup end")
            tap(skip)
        }
        see(any(prefix: t("Uneto {1} od {2} kcal. Prikaži detalje.").components(separatedBy: "{1}")[0]), "početna")
        sleep(1)
        look("10 today")
        app.swipeUp()
        look("11 today, scrolled")

        tap(button("Raspored"))
        look("20 schedule")
        tap(button("Obrok"))
        look("30 meals")
        tap(button("Unesi ručno"))
        look("31 meal editor")
        let kcal = app.textFields.element(boundBy: 1)
        tap(kcal)
        kcal.typeText("455")
        look("32 meal editor, 455 typed")
        tap(button("Otkaži"))
        tap(button("Trening"))
        look("40 training")
        app.swipeUp()
        look("41 training, scrolled")
        app.swipeDown()
        tap(button("Napredak"))
        look("42 progress")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.1)).tap()

        tap(button("Nalog"))
        look("50 account")
        for (index, name) in ["O tebi", "Cilj i plan", "Navike", "Asistent"].enumerated() {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t(name) + ",")).firstMatch
            guard row.waitForExistence(timeout: 3) else { left.append("Row not found in Account: \(name)"); continue }
            row.tap()
            look("5\(index + 1) account \(["about you", "goal", "habits", "assistant"][index])")
            if name == "Cilj i plan" {
                app.swipeUp()
                look("52b account goal, scrolled")
            }
            app.navigationBars.buttons.firstMatch.tap()
        }
        app.swipeUp()
        app.swipeUp()
        look("59 account, bottom")
        tap(button("Gotovo"))

        if values["WF_CHAT"] == "1" {
            openChat()
            look("60 chat")
            send("#week")
            sleep(2)
            look("61 chat week")
            send("#suggest")
            see(any(prefix: "Test omelet"), "predlog obroka")
            look("62 chat meal suggestion")
        }
        note("findings", left.joined(separator: "\n"))
    }

    private func look(_ name: String) {
        usleep(700_000)
        shot(name)
        let serbian = untranslated
        let shown = Set(app.staticTexts.allElementsBoundByIndex.map(\.label) + app.buttons.allElementsBoundByIndex.map(\.label))
        for text in shown.intersection(serbian).sorted() { left.append("\(name): still in Serbian: \(text)") }
    }
}
