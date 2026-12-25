import SwiftData
import SwiftUI

/// Nalog iza avatara: ista podešavanja kao pri prvom pokretanju, asistent, prekidači i podaci.
struct AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @AppStorage("profile.weight") private var weight = 130.0
    @AppStorage("profile.height") private var height = 178
    @AppStorage("profile.target") private var target = 115.0
    @AppStorage("profile.weeks") private var weeks = 13
    @AppStorage("plan.kcal") private var planKcal = 2300
    @AppStorage("plan.protein") private var planProtein = 200
    @AppStorage("reminders.on") private var remindersOn = false
    @AppStorage("today.showBurn") private var showBurn = true

    @State private var link = AssistantLink.current
    @State private var confirmDelete = false

    /// Znak, ime i verzija na dnu Naloga.
    private var brand: some View {
        HStack(spacing: 8) {
            Image("WorkfreakMark")
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            Text("Workfreak")
                .font(.system(size: 15, weight: .heavy))
            Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private func short(_ value: Double) -> String {
        Fmt.number(value, digits: value == value.rounded() ? 0 : 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    profile
                    assistant
                    switches
                    data
                    brand
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.ground.ignoresSafeArea())
            // Stanje veze se čita iznova pri povratku sa ekrana Asistent.
            .onAppear { link = AssistantLink.current }
            .navigationTitle("Nalog")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotovo") { dismiss() }
                }
            }
            .confirmationDialog("Obrisati sve obroke i treninge sa ovog telefona?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Obriši sve podatke", role: .destructive) {
                    try? context.delete(model: Meal.self)
                    try? context.delete(model: ExerciseLog.self)
                    try? context.save()
                }
                Button("Otkaži", role: .cancel) {}
            } message: {
                Text("Ovo se ne može vratiti. Podaci u Apple Health-u ostaju netaknuti.")
            }
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .preferredColorScheme(.light)
    }

    // MARK: Ti i cilj

    private var profile: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                NavigationLink {
                    editor("O tebi") { ProfileFields() }
                } label: {
                    row(symbol: "figure.stand", tint: Theme.sky, title: "O tebi", value: "\(short(weight)) kg · \(height) cm")
                }
                .buttonStyle(.plain)
                Rectangle()
                    .fill(Theme.ground)
                    .frame(height: 1)
                    .padding(.horizontal, 14)
                NavigationLink {
                    editor("Cilj i plan") { GoalFields() }
                } label: {
                    row(symbol: "flag.fill", tint: Theme.peach, title: "Cilj i plan", value: "\(short(target)) kg za \(weeks) nedelja")
                }
                .buttonStyle(.plain)
            }
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))

            HStack(spacing: 8) {
                planTile(Fmt.number(planKcal), "kcal na dan treninga")
                planTile("\(planProtein) g", "proteina dnevno")
            }
        }
    }

    private func editor<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(Theme.ground.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(symbol: String, tint: Color, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .heavy))
                Text(value)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.navIdle)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 66)
        .contentShape(Rectangle())
    }

    private func planTile(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 22, weight: .heavy))
                .monospacedDigit()
            Text(caption)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.navIdle)
        }
        .foregroundStyle(Theme.ground)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.darkTile))
        .accessibilityElement(children: .combine)
    }

    // MARK: Asistent

    private var assistant: some View {
        NavigationLink {
            editor("Asistent") { AssistantConnectionPanel() }
        } label: {
            row(
                symbol: link.isConnected ? "checkmark" : "sparkles",
                tint: link.isConnected ? Theme.sage : Theme.butter,
                title: "Asistent",
                value: link.summary
            )
        }
        .buttonStyle(.plain)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.card).shadow(color: Theme.shadow, radius: 14, y: 8))
    }

    // MARK: Prekidači

    private var switches: some View {
        settingsCard {
            VStack(spacing: 4) {
                Toggle(isOn: $remindersOn) {
                    toggleText("Podsetnici", "Tri dnevno: 9:30, 15:00 i 22:30.")
                }
                .onChange(of: remindersOn) { _, isOn in
                    if isOn {
                        Task { remindersOn = await Reminders.enable() }
                    } else {
                        Reminders.disable()
                    }
                }
                Rectangle()
                    .fill(Theme.ground)
                    .frame(height: 1)
                    .padding(.vertical, 6)
                Toggle(isOn: $showBurn) {
                    toggleText("Potrošnja na početnoj", "Red sa potrošenim kalorijama iz koraka i treninga.")
                }
            }
            .tint(Theme.accent)
        }
    }

    private func toggleText(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 16, weight: .heavy))
            Text(note)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
        }
    }

    // MARK: Podaci

    private var data: some View {
        settingsCard {
            VStack(alignment: .leading, spacing: 10) {
                settingsLabel("Podaci")
                Text("Apple Health: koraci, potrošnja, težina, san i puls. Dozvole menjaš u Settings → Health → Data Access & Devices → Workfreak.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Obriši sve podatke", role: .destructive) {
                    confirmDelete = true
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.red)
                .frame(minHeight: 44)
            }
        }
    }
}
