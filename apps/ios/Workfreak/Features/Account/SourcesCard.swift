import SwiftUI

/// Odakle su brojevi u planu: formula ili preporuka i veza ka izvoru. Stoji uz plan i u Nalogu, da se lako nađe.
/// Kad se promeni računica u `Plan` ili granica u pregledu nedelje, menja se i ovde.
struct SourcesCard: View {
    @State private var expanded = false

    private struct Source: Identifiable {
        let title: String
        let text: String
        let name: String
        let url: String
        var id: String { url }
    }

    private var sources: [Source] {
        [
            Source(title: L("Kalorije"), text: L("Potrošnja u mirovanju po formuli Mifflin–St Jeor, puta 1,55 za kretanje i trening. Kad mršaviš, oduzima se ono što rok traži."), name: "Mifflin et al., 1990", url: "https://pubmed.ncbi.nlm.nih.gov/2305711/"),
            Source(title: L("Proteini"), text: L("Oko 1,75 g po kilogramu ciljne težine. Preporuka za one koji treniraju je 1,4 do 2 g po kilogramu."), name: "ISSN, 2017", url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC5477153/"),
            Source(title: L("Tempo"), text: L("Postepeno mršavljenje je oko 0,5 do 0,9 kg nedeljno."), name: "CDC", url: "https://www.cdc.gov/healthy-weight-growth/losing-weight/index.html"),
            Source(title: L("Najmanji unos"), text: L("Bez lekara ne ispod 1.200 kcal dnevno za žene i 1.500 za muškarce."), name: "Harvard Health", url: "https://www.harvardhealth.org/staying-healthy/calorie-counting-made-easy"),
            Source(title: L("Zdrava težina"), text: L("BMI od 18,5 do 25. To je samo gruba mera."), name: "CDC", url: "https://www.cdc.gov/bmi/adult-calculator/bmi-categories.html"),
            Source(title: L("San"), text: L("Bar 7 h za odrasle do 60 godina."), name: "CDC", url: "https://www.cdc.gov/sleep/about/index.html"),
            Source(title: L("Koraci"), text: L("7.000 dnevno je dostižan cilj koji se vezuje za bolje zdravlje."), name: "Lancet Public Health, 2025", url: "https://pubmed.ncbi.nlm.nih.gov/40713949/"),
        ]
    }

    var body: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    Haptics.tap()
                    withAnimation(.snappy(duration: 0.3)) { expanded.toggle() }
                } label: {
                    HStack(spacing: Space.row) {
                        Image(systemName: "book")
                            .font(.symbol(15))
                            .frame(width: 20)
                        Text(L("Odakle brojevi"))
                            .font(.app(.strong))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.symbol(13, .bold))
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(expanded ? L("Sakrij izvore") : L("Prikaži izvore"))

                Unfold(open: expanded) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(sources) { source in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.title)
                                    .font(.app(.value))
                                Text(source.text)
                                    .font(.app(.note))
                                    .foregroundStyle(Theme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let url = URL(string: source.url) {
                                    Link(destination: url) {
                                        HStack(spacing: 4) {
                                            Text(source.name)
                                            Image(systemName: "arrow.up.right")
                                                .font(.symbol(11, .bold))
                                        }
                                        .frame(minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                    }
                                    .font(.app(.action))
                                    .accessibilityLabel(L("Izvor: \(source.name)"))
                                }
                            }
                        }
                        Text(L("Kalorije obroka sa slike i iz razgovora procenjuje veštačka inteligencija i može da pogreši. Pre veće promene ishrane ili treninga pitaj lekara."))
                            .font(.app(.note))
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 6)
                }
            }
        }
        .foregroundStyle(Theme.ink)
    }
}
