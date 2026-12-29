import SwiftUI

// Imena za slova, uglove i razmake. Brojevi stoje samo ovde, a boje u `Theme`.
// Pravila i primeri su u docs/design-system.md, a `check-design.py` javlja kad neko upiše broj mimo njih.

/// Stil teksta: šta tekst predstavlja, a ne kolika su slova. Koristi se kao `.font(.app(.body))`.
enum TextRole: CaseIterable {
    /// Jedan broj zbog kog stranica postoji.
    case hero
    /// Broj koji se podešava ili prati na svojoj kartici: težina na vagi, uneto danas.
    case big
    /// Glavni broj kartice ili unosa, i naslov koraka u prvom pokretanju.
    case number
    /// Broj u polju koje se menja ili ističe.
    case title
    /// Ime stranice, naslov lista, zbir u redu.
    case heading
    /// Naslov kartice, pitanje, dugme koje upisuje.
    case card
    /// Glavno dugme i ime koje se kuca.
    case button
    /// Vrednost u polju sa brojem, ime stavke u spisku.
    case strong
    /// Vrednost na kockici, manji naslov, dugme u kartici.
    case value
    /// Istaknut tekst u redu i jedinica uz veliki broj.
    case medium
    /// Tekst koji se čita duže: razgovor, uvod, polje za kucanje.
    case reading
    /// Manje dugme, izbor, broj u redu.
    case action
    /// Objašnjenje.
    case body
    /// Naziv iznad polja ili grupe, i drugi red uz naslov.
    case label
    /// Sitnija napomena.
    case note
    /// Kratak naziv uz vrednost.
    case captionStrong
    /// Naziv u polju sa brojem.
    case caption
    /// Najsitniji tekst: jedinica, dan, na šta se broj odnosi.
    case micro

    var size: CGFloat {
        switch self {
        case .hero: return 52
        case .big: return 40
        case .number: return 30
        case .title: return 22
        case .heading: return 20
        case .card, .button: return 17
        case .strong: return 16
        case .value, .medium, .reading: return 15
        case .action, .body: return 14
        case .label, .note: return 13
        case .captionStrong, .caption: return 12
        case .micro: return 11
        }
    }

    var weight: Font.Weight {
        switch self {
        case .hero, .big, .number, .title, .heading, .card, .strong, .value: return .heavy
        case .button, .action: return .bold
        case .medium, .label, .captionStrong, .micro: return .semibold
        case .reading, .body, .note, .caption: return .regular
        }
    }
}

extension Font {
    static func app(_ role: TextRole) -> Font {
        .system(size: role.size, weight: role.weight)
    }

    /// Ikonica (SF Symbols). Veličina prati krug ili red u kom stoji.
    static func symbol(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight)
    }
}

/// Zaobljenja, od najmanje površine ka najvećoj. Uvek uz `style: .continuous`.
enum Radius {
    /// Stubić u grafikonu.
    static let bar: CGFloat = 8
    /// Sličica.
    static let thumb: CGFloat = 14
    /// Polje sa brojem ili za unos.
    static let box: CGFloat = 16
    /// Red u kartici.
    static let row: CGFloat = 18
    /// Poruka u razgovoru.
    static let bubble: CGFloat = 20
    /// Kockica, red spiska, kartica asistenta.
    static let tile: CGFloat = 22
    /// Kartica preko cele širine.
    static let card: CGFloat = 26
    /// Glavne kartice: unos, predlog, nedelja.
    static let hero: CGFloat = 28
    /// Kartica otvorena iznad stranice.
    static let open: CGFloat = 30
    /// Donja ivica stranice, iznad trake.
    static let page: CGFloat = 40
}

/// Razmaci koji moraju da budu isti na svim ekranima. Unutar kartice se biraju 2, 4, 6, 8, 10, 12, 14 ili 16.
enum Space {
    /// Od ivice ekrana do sadržaja.
    static let page: CGFloat = 18
    /// Između kartica na stranici.
    static let cards: CGFloat = 12
    /// Između kockica, polja i dugmadi u redu.
    static let row: CGFloat = 8
}
