import SwiftUI

/// Dugme koje otvara Apple-ov upit za čitanje Health-a. Vidi se samo dok korisnik nije ni pitan.
struct ConnectHealth: View {
    let health: HealthStore
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Koraci, san, puls i težina mogu da stižu sami iz Apple Health-a. Aplikacija ga samo čita."))
                .font(.app(.body))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Haptics.tap()
                asking = true
                Task {
                    await health.load(ask: true)
                    WeightSync.adopt(health: health.weightLatest, measuredAt: health.weightLatestDate)
                    asking = false
                }
            } label: {
                Text(L("Poveži Apple Health"))
                    .font(.app(.value))
                    .foregroundStyle(Theme.ground)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 46)
                    .background(Capsule().fill(Theme.ink))
            }
            .buttonStyle(.plain)
            .disabled(asking)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
