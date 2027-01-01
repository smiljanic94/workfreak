import Observation
import SwiftUI

/// Stanje jedne veze. Vidi se i oblikom, ne samo bojom: tačka dole je povezano, značka gore traži pažnju,
/// a crta preko znaka znači da veze nema.
enum LinkState: Equatable {
    case ok, attention, off
    /// Još se ne zna, na primer dok se Apple Health čita.
    case unknown

    var spoken: String {
        switch self {
        case .ok: return L("povezano")
        case .attention: return L("traži pažnju")
        case .off: return L("nije povezano")
        case .unknown: return L("proverava se")
        }
    }
}

/// Šta telefon zna o satu. Menja ga `WatchLink`, kad se veza uspostavi ili promeni.
@MainActor
@Observable
final class WatchState {
    static let shared = WatchState()

    enum Kind {
        /// Veza sa satom još nije uspostavljena.
        case unknown
        /// Telefon nema uparen sat.
        case none
        /// Sat je uparen, ali aplikacije na njemu nema.
        case noApp
        case ready
    }

    var kind: Kind = .unknown

    /// Sat ne meri: broj koga nema nije loš dan, nego veza koje nema.
    var missing: Bool { kind == .none || kind == .noApp }
}

/// Jedna veza: šta je, u kom je stanju i šta je popravlja.
struct LinkItem: Identifiable, Equatable {
    enum Kind: String {
        case health, watch, assistant, calendar, computer
    }

    let kind: Kind
    let state: LinkState
    /// Jedan red ispod imena: šta to stanje znači.
    let note: String
    /// Natpis dugmeta koje vezu popravlja. Bez njega red samo objašnjava.
    var action: String?

    var id: String { kind.rawValue }

    var symbol: String {
        switch kind {
        case .health: return "heart"
        case .watch: return "applewatch"
        case .assistant: return "sparkles"
        case .calendar: return "calendar"
        case .computer: return "laptopcomputer"
        }
    }

    var name: String {
        switch kind {
        case .health: return L("Apple Health")
        case .watch: return L("Apple Watch")
        case .assistant: return L("Asistent")
        case .calendar: return L("Kalendar")
        case .computer: return L("Računar")
        }
    }
}

/// Stanje svake veze, onako kako ga telefon stvarno zna.
@MainActor
enum Links {
    /// Apple ne otkriva da li je čitanje dozvoljeno. Zato „povezano“ znači da podaci stižu, a ne da je dozvola data.
    static func health(_ health: HealthStore) -> LinkItem {
        // Dok se već pročitani podaci osvežavaju, znak ostaje kakav je bio.
        if health.hasData {
            switch health.freshness {
            case 0: return LinkItem(kind: .health, state: .ok, note: L("Podaci stižu, poslednji danas"))
            case 1: return LinkItem(kind: .health, state: .ok, note: L("Podaci stižu, poslednji juče"))
            default: return LinkItem(kind: .health, state: .attention, note: L("Dva dana ne stiže ništa. Dozvole su u Settings → Health → Data Access & Devices."))
            }
        }
        switch health.status {
        case .idle, .loading, .loaded:
            return LinkItem(kind: .health, state: .unknown, note: L("Čitam podatke"))
        case .notAsked:
            return LinkItem(kind: .health, state: .off, note: L("Dozvola još nije tražena"), action: L("Poveži"))
        case .unavailable:
            return LinkItem(kind: .health, state: .off, note: L("Nije dostupan na ovom uređaju"))
        case .failed:
            return LinkItem(kind: .health, state: .attention, note: L("Čitanje nije uspelo. Povuci stranicu nadole da probaš ponovo."))
        }
    }

    static func watch() -> LinkItem {
        switch WatchState.shared.kind {
        case .unknown: return LinkItem(kind: .watch, state: .unknown, note: L("Tražim sat"))
        case .none: return LinkItem(kind: .watch, state: .off, note: L("Telefon nema uparen sat"))
        case .noApp: return LinkItem(kind: .watch, state: .attention, note: L("Sat je uparen, ali Workfreak nije na njemu. Instaliraj ga u aplikaciji Watch."))
        case .ready: return LinkItem(kind: .watch, state: .ok, note: L("Uparen, Workfreak je na satu"))
        }
    }

    static func assistant() -> LinkItem {
        let link = AssistantLink.current
        if !link.isConnected {
            return LinkItem(kind: .assistant, state: .off, note: L("Bez pozivnog koda i ključa. Predlog tada piše telefon."), action: L("Poveži"))
        }
        if !AssistantConsent.given {
            return LinkItem(kind: .assistant, state: .attention, note: L("Čeka tvoj pristanak"), action: L("Pregledaj"))
        }
        return LinkItem(kind: .assistant, state: .ok, note: link.summary)
    }

    static func calendar(_ calendar: CalendarStore) -> LinkItem {
        switch calendar.status {
        case .ready: return LinkItem(kind: .calendar, state: .ok, note: L("Čita samo zauzete termine"))
        case .denied: return LinkItem(kind: .calendar, state: .off, note: L("Nije dozvoljen. Dozvola je u Settings → Workfreak."))
        case .unknown: return LinkItem(kind: .calendar, state: .off, note: L("Dozvola još nije tražena"), action: L("Dozvoli"))
        }
    }

    static func computer() -> LinkItem {
        let links = AgentSync.shared.links
        if links.isEmpty {
            return LinkItem(kind: .computer, state: .off, note: L("Claude Code na računaru"), action: L("Poveži"))
        }
        let names = links.map(\.name).joined(separator: ", ")
        return LinkItem(kind: .computer, state: links.contains { $0.lost } ? .attention : .ok, note: names, action: links.contains { $0.lost } ? L("Pregledaj") : nil)
    }

    /// Tri znaka u zaglavlju početne.
    static func marks(health: HealthStore) -> [LinkItem] {
        [Self.health(health), watch(), assistant()]
    }

    static func all(health: HealthStore, calendar: CalendarStore) -> [LinkItem] {
        marks(health: health) + [Self.calendar(calendar), computer()]
    }

    static func spoken(_ items: [LinkItem]) -> String {
        L("Veze") + ". " + items.map { $0.name + ": " + $0.state.spoken }.joined(separator: ". ")
    }
}

/// Znak jedne veze sa oznakom stanja.
struct LinkMark: View {
    let item: LinkItem
    /// Bez oznake stanja, kad red pored znaka već kaže isto.
    var bare = false

    var body: some View {
        let off = item.state == .off
        Image(systemName: item.symbol)
            .font(.symbol(15))
            .foregroundStyle(off ? Theme.muted : Theme.ink)
            .frame(width: 24, height: 24)
            .overlay {
                if off {
                    // Svetla ivica odvaja crtu od znaka ispod nje.
                    ZStack {
                        Capsule().fill(Theme.ground).frame(width: 25, height: 5)
                        Capsule().fill(Theme.muted).frame(width: 24, height: 2)
                    }
                    .rotationEffect(.degrees(45))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if item.state == .ok, !bare {
                    Circle().fill(Theme.good)
                        .frame(width: 7, height: 7)
                        .padding(1.5)
                        .background(Circle().fill(Theme.ground))
                        .offset(x: 3, y: 3)
                }
            }
            .overlay(alignment: .topTrailing) {
                if item.state == .attention, !bare {
                    Circle().fill(Theme.accent)
                        .frame(width: 8, height: 8)
                        .padding(1.5)
                        .background(Circle().fill(Theme.ink))
                        .offset(x: 4, y: -4)
                }
            }
            .animation(.snappy(duration: 0.25), value: item.state)
            .accessibilityHidden(true)
    }
}

/// Kartica „Veze“: izrasta iz tri znaka u zaglavlju. Svaki red kaže šta telefon zna i nudi jedan dodir kad nešto fali.
struct LinksCard: View {
    let items: [LinkItem]
    var onAction: (LinkItem.Kind) -> Void
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Space.row) {
                Text(L("Veze"))
                    .font(.app(.card))
                Spacer(minLength: 0)
                DetailRoundButton(symbol: "xmark", label: L("Zatvori"), fill: Theme.ground, action: onClose)
            }
            .padding(.leading, 16)
            .padding(.trailing, DetailCorner.trailing)
            .padding(.top, DetailCorner.top)

            ForEach(items) { item in
                row(item)
            }

            Text(L("Telefon iz Apple Health-a samo čita. Gotov trening u Health upisuje sat."))
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Veze"))
    }

    private func row(_ item: LinkItem) -> some View {
        HStack(spacing: 10) {
            LinkMark(item: item, bare: true)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.ground))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.app(.strong))
                Text(item.note)
                    .font(.app(.label))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name + ": " + item.state.spoken + ". " + item.note)
            Spacer(minLength: 8)
            if let action = item.action {
                Button {
                    Haptics.tap()
                    onAction(item.kind)
                } label: {
                    Text(action)
                        .font(.app(.action))
                        .foregroundStyle(Theme.ground)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Theme.ink))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.name + ": " + action)
            } else if item.state == .ok {
                Image(systemName: "checkmark")
                    .font(.symbol(12, .bold))
                    .foregroundStyle(Theme.card)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Theme.good))
                    .padding(.trailing, 8)
                    .accessibilityHidden(true)
            } else if item.state == .attention {
                Circle().fill(Theme.accent)
                    .frame(width: 10, height: 10)
                    .padding(1.5)
                    .background(Circle().fill(Theme.ink))
                    .padding(.trailing, 16)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 56)
        .padding(.leading, 16)
        .padding(.trailing, DetailCorner.trailing)
    }
}
