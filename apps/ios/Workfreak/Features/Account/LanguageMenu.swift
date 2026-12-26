import SwiftUI

/// Birač jezika: dodir na sadržaj otvara spisak jezika, svaki pod svojim imenom.
/// Izbor važi odmah za celu aplikaciju i čuva se; podsetnici se zakazuju ponovo, na novom jeziku.
struct LanguageMenu<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Menu {
            ForEach(AppLang.allCases) { lang in
                Button {
                    choose(lang)
                } label: {
                    if lang == AppLanguage.shared.current {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            content()
                .foregroundStyle(Theme.ink)
        }
        .buttonStyle(.plain)
        .tint(Theme.ink)
        .accessibilityLabel(L("Jezik") + ": " + AppLanguage.shared.current.nativeName)
    }

    private func choose(_ lang: AppLang) {
        guard lang != AppLanguage.shared.current else { return }
        AppLanguage.shared.chosen = lang
        Haptics.select()
        NotificationReceiver.shared.start()
        Task { await Reminders.refresh() }
    }
}
