import Foundation
import SwiftData

/// Baza obroka i treninga, uvek u folderu same aplikacije.
///
/// Otkad aplikacija deli grupu sa vidžetom, SwiftData bi bazu bez pitanja preselio u grupu, a staru kopiju ostavio
/// na telefonu, gde je „Obriši sve podatke“ ne bi dohvatilo. Vidžetu baza ne treba: on čita samo `DaySnapshot`.
enum Database {
    static func open() throws -> ModelContainer {
        let home = ModelConfiguration(groupContainer: .none)
        let url = bringBack(to: home.url)
        return try ModelContainer(
            for: Meal.self, ExerciseLog.self,
            configurations: url == home.url ? home : ModelConfiguration(url: url)
        )
    }

    /// Probne verzije su bazu već preselile u grupu, pa je tamo najnovija. Vraća je na staro mesto i briše iz grupe.
    /// Dok premeštanje ne uspe do kraja, važi baza u grupi; prekinuto premeštanje se ponavlja pri sledećem pokretanju.
    private static func bringBack(to target: URL) -> URL {
        let files = FileManager.default
        guard let group = files.containerURL(forSecurityApplicationGroupIdentifier: DaySnapshot.group) else { return target }
        let source = group.appending(path: "Library/Application Support/default.store")
        guard files.fileExists(atPath: source.path) else { return target }

        func file(_ base: URL, _ suffix: String) -> URL { URL(fileURLWithPath: base.path + suffix) }
        do {
            try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Uz bazu ide i `-wal`, u kome su poslednje izmene; `-shm` se pravi iznova.
            let parts = ["-wal", ""].filter { files.fileExists(atPath: file(source, $0).path) }
            for part in parts {
                try? files.removeItem(at: file(target, ".novo" + part))
                try files.copyItem(at: file(source, part), to: file(target, ".novo" + part))
            }
            for part in ["", "-wal", "-shm"] where files.fileExists(atPath: file(target, part).path) {
                try files.removeItem(at: file(target, part))
            }
            for part in parts {
                try files.moveItem(at: file(target, ".novo" + part), to: file(target, part))
            }
            try files.removeItem(at: source)
        } catch {
            return source
        }
        try? files.removeItem(at: file(source, "-wal"))
        try? files.removeItem(at: file(source, "-shm"))
        return target
    }
}
