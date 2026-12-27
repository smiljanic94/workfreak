import AVFoundation
import SwiftUI
import Vision
import VisionKit

/// Čita bar-kod sa pakovanja. Slika se obrađuje na telefonu; dalje ide samo pročitan broj.
struct BarcodeScanner: View {
    var onCode: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var failed = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if !failed {
                    CodeScanner(symbologies: [.ean13, .ean8, .upce], isValid: FoodLookup.isCode, onCode: finish, failed: $failed)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .accessibilityLabel(L("Kamera traži bar-kod"))
                }
                HStack(spacing: 10) {
                    TextField(L("Broj ispod crtica"), text: $typed)
                        .font(.system(size: 17, weight: .semibold))
                        .keyboardType(.numberPad)
                        .focused($typing)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .background(Capsule().fill(Theme.card))
                    Button {
                        finish(typed)
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Theme.ground)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(Theme.ink))
                            .opacity(FoodLookup.isCode(typed) ? 1 : 0.35)
                    }
                    .buttonStyle(.plain)
                    .disabled(!FoodLookup.isCode(typed))
                    .accessibilityLabel(L("Potraži proizvod"))
                }
                Text(L("Samo broj sa pakovanja ide bazi \(FoodProduct.source). Slika ostaje na telefonu."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if failed { Spacer(minLength: 0) }
            }
            .padding(18)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(L("Bar-kod"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Otkaži")) { dismiss() }
                }
            }
            .onChange(of: failed) { _, failed in if failed { typing = true } }
        }
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
    }

    private func finish(_ code: String) {
        guard FoodLookup.isCode(code) else { return }
        Haptics.success()
        onCode(code)
        dismiss()
    }
}

/// Kamera koja traži jedan ispravan kôd. Prvo pita za dozvolu; bez kamere je prazna i javi `failed`.
struct CodeScanner: View {
    var symbologies: [VNBarcodeSymbology]
    var isValid: (String) -> Bool
    var onCode: (String) -> Void
    @Binding var failed: Bool
    /// Telefon za skener kaže da ga nema dok kamera nije dozvoljena, pa se prvo pita.
    @State private var asked = false

    var body: some View {
        Group {
            if asked, !failed {
                CodeCamera(symbologies: symbologies, isValid: isValid, onCode: onCode) { failed = true }
            }
        }
        .task {
            if DataScannerViewController.isSupported { _ = await AVCaptureDevice.requestAccess(for: .video) }
            asked = true
            if !DataScannerViewController.isSupported || !DataScannerViewController.isAvailable { failed = true }
        }
    }
}

private struct CodeCamera: UIViewControllerRepresentable {
    var symbologies: [VNBarcodeSymbology]
    var isValid: (String) -> Bool
    var onCode: (String) -> Void
    var onFail: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(isValid: isValid, onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: symbologies)], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        guard !scanner.isScanning, !context.coordinator.done else { return }
        do {
            try scanner.startScanning()
        } catch {
            // Kamera je zauzeta ili zabranjena: ostaje kucanje broja.
            Task { @MainActor in onFail() }
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let isValid: (String) -> Bool
        let onCode: (String) -> Void
        private(set) var done = false

        init(isValid: @escaping (String) -> Bool, onCode: @escaping (String) -> Void) {
            self.isValid = isValid
            self.onCode = onCode
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            let codes = added.compactMap { item -> String? in
                guard case .barcode(let code) = item else { return nil }
                return code.payloadStringValue
            }
            // Isti kôd ostaje u kadru; važi prvi put.
            guard !done, let code = codes.first(where: isValid) else { return }
            done = true
            scanner.stopScanning()
            onCode(code)
        }
    }
}
