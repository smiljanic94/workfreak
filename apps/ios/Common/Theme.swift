import SwiftUI

/// Boje i oblici sa platna, u Workfreak brendingu: tamnoplava umesto crne, sive sa primesom plave.
enum Theme {
    static let ground = Color(hex: 0xF2EFE9)
    /// Podloga dok je iznad stranice otvorena kartica: `ground` ispod crne od 40%.
    static let groundDimmed = Color(hex: 0x918F8C)
    static let ink = Color(hex: 0x071952)
    static let muted = Color(hex: 0x5A6283)
    static let card = Color.white
    static let peach = Color(hex: 0xF7D8BF)
    static let peachSoft = Color(hex: 0xFBEADC)
    static let peachInk = Color(hex: 0x4A5380)
    static let sky = Color(hex: 0xD3E4EE)
    /// Plava za linije i crtice na belom, gde je `sky` presvetla.
    static let skyInk = Color(hex: 0x5F93AD)
    static let sage = Color(hex: 0xDCE7CC)
    static let butter = Color(hex: 0xF4E7B4)
    static let lilac = Color(hex: 0xE7D9EE)
    static let accent = Color(hex: 0xF0894A)
    /// Navike: zeleno je „nije se desilo“ ili „urađeno“, crveno je „desilo se“. Crveno je i za grešku i brisanje. Crvena je i tamnija, da se razlikuju i bez boja.
    static let good = Color(hex: 0x4C9F68)
    static let bad = Color(hex: 0xC93B2E)
    /// Zelena za tekst na belom, gde je `good` presvetla.
    static let goodInk = Color(hex: 0x2C6E3F)
    static let darkTile = Color(hex: 0x172E76)
    static let navIdle = Color(hex: 0x97A1C8)
    static let suggestionMuted = Color(hex: 0xB9C1DE)
    static let suggestionBody = Color(hex: 0xE3E7F4)
    /// Crteži vežbi: pod i sprava.
    static let figureFloor = Color(hex: 0xCFC9BF)
    static let figureGear = skyInk
    /// Meka senka kartice na krem podlozi.
    static let shadow = Color(hex: 0x071952).opacity(0.07)
    /// Topla senka ispod breskva kartice.
    static let peachShadow = Color(hex: 0xA3602C).opacity(0.14)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// Brojevi i datumi u zapisu izabranog jezika: na srpskom 6.420 i 129,4.
enum Fmt {
    static var locale: Locale { AppLanguage.shared.current.locale }

    static func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.locale(locale).precision(.fractionLength(digits)))
    }

    static func number(_ value: Int) -> String {
        number(Double(value))
    }

    /// Kilaža tega: 100 ili 102,5, bez nule iza zareza.
    static func kilos(_ value: Double) -> String {
        number(value, digits: value == value.rounded() ? 0 : 1)
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    /// Vreme kao 09:30.
    static func time(_ date: Date) -> String {
        clock.string(from: date)
    }

    static func today() -> String {
        let text = Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Jedno slovo za dan u nedelji, od nedelje: na srpskom N, P, U, S, Č, P, S.
    static func dayLetter(_ date: Date) -> String {
        let letters: [String]
        switch AppLanguage.shared.current {
        case .sr: letters = ["N", "P", "U", "S", "Č", "P", "S"]
        case .en: letters = ["S", "M", "T", "W", "T", "F", "S"]
        case .de: letters = ["S", "M", "D", "M", "D", "F", "S"]
        case .es: letters = ["D", "L", "M", "X", "J", "V", "S"]
        case .fr: letters = ["D", "L", "M", "M", "J", "V", "S"]
        }
        let index = Calendar.current.component(.weekday, from: date) - 1
        return letters.indices.contains(index) ? letters[index] : ""
    }
}
