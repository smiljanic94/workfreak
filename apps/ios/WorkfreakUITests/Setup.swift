import XCTest

/// Priprema simulatora. `testlab.py` je pokreće jednom za svaki, jer Apple Health ne može da se odobri iz komandne linije.
/// Usput proverava ono što se vidi samo na novom simulatoru: aplikacija sama ne traži Health, a dugme ga traži.
final class Setup: Lab {
    func testAllowHealth() throws {
        try open("emma")
        sleep(3)
        XCTAssertFalse(healthSheetIsOpen, "Health se traži iako ga korisnik nije tražio.")
        tap(any(prefix: t("San") + ": "))
        let connect = button("Poveži Apple Health")
        see(connect, "dugme za Apple Health")
        shot("connect health")
        tap(connect)
        let limit = Date().addingTimeInterval(15)
        while !healthSheetIsOpen, Date() < limit { usleep(300_000) }
        XCTAssertTrue(approveHealthSheet(), "Dugme nije otvorilo list za Apple Health.")
        XCTAssertTrue(connect.waitForNonExistence(timeout: 10))
        // Upis probnih podataka traži još jednu dozvolu, koju prava aplikacija nema.
        try open("marko")
        allowHealth()
    }
}
