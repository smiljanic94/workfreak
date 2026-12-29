import SwiftUI

/// Brz upis današnje težine sa donje trake. Važi kao merenje: plan (kalorije i proteini) se ne preračunava,
/// a u Apple Health se ne upisuje ništa.
struct WeightQuickSheet: View {
    @AppStorage(WeightSync.weightKey) private var weight = Plan.Defaults.weight
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double

    init(current: Double) {
        _value = State(initialValue: (current * 10).rounded() / 10)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Image(systemName: "scalemass")
                    .font(.symbol(16))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.6)))
                    .accessibilityHidden(true)
                Text(L("Težina"))
                    .font(.app(.card))
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.symbol(15, .bold))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.6)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Zatvori"))
            }

            HStack(alignment: .firstTextBaseline, spacing: Space.row) {
                Text(Fmt.number(value, digits: 1))
                    .font(.app(.hero))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("kg")
                    .font(.app(.medium))
                    .foregroundStyle(Theme.muted)
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: Space.row) {
                step(-1, "minus", L("Kilogram manje"))
                step(-0.1, "minus", L("Sto grama manje"), small: true)
                step(0.1, "plus", L("Sto grama više"), small: true)
                step(1, "plus", L("Kilogram više"))
            }

            Button {
                save()
            } label: {
                Label(L("Upiši"), systemImage: "checkmark")
                    .font(.app(.button))
                    .foregroundStyle(Theme.ground)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(Theme.ink))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 12)
        .foregroundStyle(Theme.ink)
        .presentationDetents([.height(330)])
        .presentationBackground(Theme.sky)
        .presentationCornerRadius(34)
        .preferredColorScheme(.light)
    }

    /// Veliko dugme menja ceo kilogram, malo sto grama.
    private func step(_ amount: Double, _ symbol: String, _ label: String, small: Bool = false) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy(duration: 0.2)) {
                value = min(220, max(40, ((value + amount) * 10).rounded() / 10))
            }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.symbol(small ? 13 : 17, .bold))
                Text(small ? "0,1" : "1")
                    .font(.app(.captionStrong))
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Color.white.opacity(small ? 0.45 : 0.7)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func save() {
        // Vrednost koja nije menjana se ne upisuje ponovo; pamti se samo da je danas potvrđena.
        if value != weight {
            weight = value
        }
        WeightSync.markManual()
        PlanProgress.markStart()
        Plan.follow()
        Haptics.success()
        dismiss()
    }
}
