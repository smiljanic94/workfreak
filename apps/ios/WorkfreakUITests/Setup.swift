import XCTest

/// Priprema simulatora. `testlab.py` je pokreće jednom za svaki, jer Apple Health ne može da se odobri iz komandne linije.
final class Setup: Lab {
    func testAllowHealth() throws {
        try open("marko")
        allowHealth()
    }
}
