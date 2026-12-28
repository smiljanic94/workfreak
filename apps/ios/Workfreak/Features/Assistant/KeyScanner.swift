import SwiftUI

/// API ključ iz QR koda sa workfreak.me/key: „workfreak-key:1:anthropic:<ključ>“. Isti oblik pravi KeyCode.tsx na sajtu.
struct KeyCode: Equatable {
    let key: String

    init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "workfreak-key", parts[1] == "1", parts[2] == "anthropic" else { return nil }
        let found = String(parts[3])
        // Administratorski ključ upravlja celom organizacijom, a ne može da zove Claude.
        guard found.wholeMatch(of: /sk-ant-[A-Za-z0-9_-]{20,300}/) != nil, !found.hasPrefix("sk-ant-admin") else { return nil }
        key = found
    }
}

/// Skeniranje ključa sa računara. Ključ ide pravo onome ko je otvorio skener, a ekran ga nigde ne prikazuje.
struct KeyScanner: View {
    var onKey: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cameraFailed = false
    #if targetEnvironment(simulator)
    @State private var typed = ""
    #endif

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Na računaru otvori workfreak.me/key, nalepi ključ i skeniraj kod koji se pojavi. Skeniraj samo kod sa svog računara."))
                    .font(.system(size: 14))
                    .fixedSize(horizontal: false, vertical: true)
                CodeScanner(isValid: { KeyCode($0) != nil }, onCode: read, failed: $cameraFailed)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .accessibilityLabel(L("Kamera traži kod sa računara"))
                if cameraFailed {
                    Text(L("Kamera nije dostupna. Dozvoli je u podešavanjima telefona, pod Workfreak."))
                        .font(.system(size: 14, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                #if targetEnvironment(simulator)
                // Simulator nema kameru. Ovo polje ne postoji u aplikaciji na telefonu.
                TextField("workfreak-key", text: $typed)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { read(typed) }
                #endif
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(L("Skeniraj sa računara"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Otkaži")) { dismiss() }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .preferredColorScheme(.light)
    }

    private func read(_ text: String) {
        guard let code = KeyCode(text) else { return }
        dismiss()
        onKey(code.key)
    }
}
