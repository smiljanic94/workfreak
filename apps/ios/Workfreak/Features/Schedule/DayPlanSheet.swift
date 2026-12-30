import SwiftUI

/// Vreme ustajanja i treninga. Važi čim se dodirne, kao i ostala podešavanja. Otvaraju ga pločice na stranici Raspored.
struct DayPlanSheet: View {
    @AppStorage(DayPlan.wakeKey) private var wake = 0
    @AppStorage(DayPlan.trainingKey) private var training = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Space.cards) {
            HStack {
                Text(L("Tvoj dan"))
                    .font(.app(.heading))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.symbol(15, .bold))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Theme.card))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Zatvori"))
            }

            settingsCard {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        settingsLabel(L("Ustajanje"))
                        Text(wake > 0 ? Habit.clock(wake) : "–")
                            .font(.app(.number))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    settingsRoundButton("minus", label: L("Ranije ustajanje")) { move(-15) }
                    settingsRoundButton("plus", label: L("Kasnije ustajanje")) { move(15) }
                }
            }

            settingsCard {
                VStack(alignment: .leading, spacing: 10) {
                    settingsLabel(L("Kad treniraš"))
                    Grid(horizontalSpacing: Space.row, verticalSpacing: Space.row) {
                        GridRow { option(.beforeWork); option(.afterWork) }
                        GridRow { option(.morning); option(.evening) }
                    }
                }
            }

            Text(L("Ako ti je svaki dan drugačiji, ostavi prazno. Tada predlozi ne pretpostavljaju kad ustaješ i treniraš. Povezan asistent dobija ono što ovde izabereš. Uz podsetnike, pola sata posle ustajanja pitam kako si i po tome biram trening."))
                .font(.app(.note))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                Haptics.tap()
                withAnimation(.snappy(duration: 0.2)) {
                    wake = 0
                    training = ""
                }
            } label: {
                Text(L("Bez stalnog vremena"))
                    .font(.app(.value))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Capsule().fill(Theme.card))
            }
            .buttonStyle(.plain)
            .disabled(isEmpty)
            .opacity(isEmpty ? 0.35 : 1)
        }
        .padding(.horizontal, Space.page)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .foregroundStyle(Theme.ink)
        .presentationDetents([.height(510)])
        .presentationBackground(Theme.ground)
        .presentationCornerRadius(34)
        .preferredColorScheme(.light)
    }

    private var isEmpty: Bool { wake == 0 && training.isEmpty }

    /// Prvi dodir upisuje polazno vreme, a svaki sledeći pomera četvrt sata.
    private func move(_ step: Int) {
        Haptics.tap()
        withAnimation(.snappy(duration: 0.2)) {
            wake = wake > 0 ? DayPlan.stored(wake + step) : DayPlan.firstWake
        }
    }

    /// Dodir na izabrano ga poništava.
    private func option(_ item: DayPlan.Training) -> some View {
        settingsChoice(item.name, on: training == item.rawValue) {
            Haptics.select()
            training = training == item.rawValue ? "" : item.rawValue
        }
    }
}
