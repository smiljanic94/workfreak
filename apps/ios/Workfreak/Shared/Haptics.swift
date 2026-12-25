import UIKit

/// Kratak dodir pod prstom za radnje: izbor, potvrda, upozorenje.
@MainActor
enum Haptics {
    /// Lak dodir: otvaranje kartice, sledeći savet, slanje poruke.
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Jači dodir: asistent, radnja potvrđena prevlačenjem.
    static func press() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Promena izbora: stranica, korak, otvoren red.
    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Upisano ili završeno.
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Obrisano ili nije uspelo.
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
