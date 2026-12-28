import AVFoundation
import SwiftUI
import VisionKit

/// Kamera koja traži jedan ispravan kôd. Prvo pita za dozvolu; bez kamere je prazna i javi `failed`.
struct CodeScanner: View {
    var isValid: (String) -> Bool
    var onCode: (String) -> Void
    @Binding var failed: Bool
    /// Telefon za skener kaže da ga nema dok kamera nije dozvoljena, pa se prvo pita.
    @State private var asked = false

    var body: some View {
        // Ne `Group`: dok je prazan, njegov `task` se ne pokreće, pa kamera nikad ne bi krenula.
        ZStack {
            if asked, !failed {
                CodeCamera(isValid: isValid, onCode: onCode) { failed = true }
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
    var isValid: (String) -> Bool
    var onCode: (String) -> Void
    var onFail: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(isValid: isValid, onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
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
