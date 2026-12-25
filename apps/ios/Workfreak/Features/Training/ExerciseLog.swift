import Foundation
import SwiftData

/// Šta je urađeno za jednu vežbu u jednom danu: koja vežba je na tom mestu i koliko serija je gotovo.
@Model
final class ExerciseLog {
    /// Početak dana kome zapis pripada.
    var day: Date = Date.now
    /// Tip treninga, na primer „donji".
    var type: String = ""
    /// Redni broj vežbe u tom tipu.
    var slot: Int = 0
    /// Ključ vežbe koja se radi na tom mestu; menja se kad se vežba zameni.
    var exercise: String = ""
    var setsDone: Int = 0

    init(day: Date, type: String, slot: Int, exercise: String, setsDone: Int) {
        self.day = day
        self.type = type
        self.slot = slot
        self.exercise = exercise
        self.setsDone = setsDone
    }
}
