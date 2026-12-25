import SwiftUI

/// Boje i oblici sa platna, u Workfreak brendingu: tamnoplava umesto crne, sive sa primesom plave.
enum Theme {
    static let ground = Color(hex: 0xF2EFE9)
    static let ink = Color(hex: 0x071952)
    static let muted = Color(hex: 0x5A6283)
    static let card = Color.white
    static let peach = Color(hex: 0xF7D8BF)
    static let peachSoft = Color(hex: 0xFBEADC)
    static let peachInk = Color(hex: 0x4A5380)
    static let sky = Color(hex: 0xD3E4EE)
    static let sage = Color(hex: 0xDCE7CC)
    static let butter = Color(hex: 0xF4E7B4)
    static let lilac = Color(hex: 0xE7D9EE)
    static let accent = Color(hex: 0xF0894A)
    static let darkTile = Color(hex: 0x172E76)
    static let navIdle = Color(hex: 0x97A1C8)
    static let suggestionMuted = Color(hex: 0xB9C1DE)
    static let suggestionBody = Color(hex: 0xE3E7F4)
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

/// Brojevi i datumi u srpskom zapisu: 6.420 i 129,4.
enum Fmt {
    static let locale = Locale(identifier: "sr_Latn_RS")

    static func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.locale(locale).precision(.fractionLength(digits)))
    }

    static func number(_ value: Int) -> String {
        number(Double(value))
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

    /// Jedno slovo za dan u nedelji: N, P, U, S, Č, P, S.
    static func dayLetter(_ date: Date) -> String {
        let letters = ["N", "P", "U", "S", "Č", "P", "S"]
        let index = Calendar.current.component(.weekday, from: date) - 1
        return letters.indices.contains(index) ? letters[index] : ""
    }
}
