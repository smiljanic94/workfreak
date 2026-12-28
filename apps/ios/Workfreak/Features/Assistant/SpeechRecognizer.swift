import Accelerate
import AVFoundation
import Observation
import Speech

/// Govor u tekst preko Appleovog prepoznavanja govora.
/// Sluša na jeziku aplikacije. Srpski Apple zasad nema, pa se sluša na hrvatskom, a zapis se vraća u srpski (`SpokenSerbian`).
@MainActor
@Observable
final class SpeechRecognizer {
    var transcript = ""
    var isListening = false
    /// Jačina glasa sa mikrofona, od 0 do 1. Pokreće talas u razgovoru; nikud se ne šalje.
    var level: Double = 0
    var problem: String?
    /// Problem se rešava u podešavanjima telefona (dozvola nije data).
    var needsSettings = false

    @ObservationIgnored private var recognizerLang: AppLang?
    @ObservationIgnored private var recognizerReady: SFSpeechRecognizer?
    /// Aplikacija je na srpskom, a sluša na srodnom jeziku.
    @ObservationIgnored private var needsSerbianSpelling = false

    /// Prepoznavač za jezik aplikacije. Pravi se ponovo kad se jezik promeni.
    private var recognizer: SFSpeechRecognizer? {
        let lang = AppLanguage.shared.current
        if recognizerLang != lang {
            recognizerLang = lang
            recognizerReady = nil
            // Za jezik koji nema, Apple ume da uzme jezik diktiranja sa tastature. Zato se bira samo sa njegovog spiska.
            let supported = SFSpeechRecognizer.supportedLocales()
            let wanted = lang.speechLocales.first { identifier in
                supported.contains { Self.sameLanguage($0, Locale(identifier: identifier)) }
            }
            if let wanted {
                recognizerReady = SFSpeechRecognizer(locale: Locale(identifier: wanted))
            }
            needsSerbianSpelling = lang == .sr && wanted?.hasPrefix("sr") != true
        }
        return recognizerReady
    }

    private static func sameLanguage(_ first: Locale, _ second: Locale) -> Bool {
        first.language.languageCode == second.language.languageCode && first.region == second.region
    }

    /// Reči koje se u aplikaciji često govore, a opšti rečnik ih slabo zna. Šalju se uz zvuk da ih prepoznavanje lakše pogodi.
    /// Samo opšte reči: korisnikove navike, obroci i beleške ovde ne idu.
    private static func vocabulary(_ lang: AppLang) -> [String] {
        let exercises = TrainingPlan.pool.values.map { $0.name.components(separatedBy: ",")[0] }.sorted()
        // Apple prima najviše oko sto; sa svim vežbama je više, pa naše reči idu prve.
        return Array(((lang == .sr ? serbianWords : []) + exercises).prefix(100))
    }

    private static let serbianWords = [
        "vežba", "nedelja", "sledeća serija", "mrtvo dizanje", "benč", "teretana", "belančevine", "ugljeni hidrati", "kilaža",
        "mleko", "hleb", "kafa", "belo meso", "belanca", "kiselo mleko", "pavlaka", "kajmak", "surutka", "ovsena kaša", "pirinač", "pasulj",
        "prebranac", "sarma", "ćevapi", "pljeskavica", "burek", "ajvar", "šargarepa", "paradajz", "spanać", "supa", "kašika", "šolja", "užina",
        "minimalni dan", "obriši", "upiši", "promeni", "podseti me"
    ]

    /// Pravi se tek kad se mikrofon prvi put uključi: samo otvaranje razgovora ne sme da čeka zvuk.
    @ObservationIgnored private lazy var engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Broj slušanja. Prekinuto slušanje javi se još jednom sa zakašnjenjem, pa se po ovome zna da nije od sadašnjeg.
    @ObservationIgnored private var round = 0

    nonisolated init() {}

    func start() async {
        guard !isListening else { return }
        problem = nil
        needsSettings = false
        transcript = ""

        guard let recognizer, recognizer.isAvailable else {
            problem = L("Prepoznavanje govora nije dostupno. Kucaj poruku ili koristi mikrofon na tastaturi.")
            return
        }
        guard await Self.speechAllowed() else {
            problem = L("Govor nije dozvoljen")
            needsSettings = true
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = L("Mikrofon nije dozvoljen")
            needsSettings = true
            return
        }

        do {
            try await Self.activateSession()
            // Dok se zvuk podešavao, razgovor je mogao da se zatvori ili da slušanje već krene.
            guard !Task.isCancelled, !isListening else {
                if !isListening {
                    Self.deactivateSession()
                }
                return
            }

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                problem = L("Mikrofon nije dostupan na ovom uređaju.")
                Self.deactivateSession()
                return
            }

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = Self.vocabulary(AppLanguage.shared.current)
            self.request = request

            input.removeTap(onBus: 0)
            Self.installTap(on: input, format: format, into: request) { [weak self] loudness in
                Task { @MainActor in
                    self?.updateLevel(loudness)
                }
            }
            engine.prepare()
            try engine.start()
            isListening = true
            round += 1
            let current = round

            task = Self.recognize(with: recognizer, request: request) { [weak self] text, finished in
                Task { @MainActor in
                    guard let self, self.round == current else { return }
                    self.update(text: text, finished: finished)
                }
            }
        } catch {
            problem = L("Slušanje nije krenulo: \(error.localizedDescription)")
            stop()
        }
    }

    func stop() {
        guard isListening || request != nil else { return }
        isListening = false
        level = 0
        if engine.isRunning {
            engine.stop()
        }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        Self.deactivateSession()
    }

    /// Skok se vidi odmah, a pad je postepen, da talas ne treperi između reči.
    private func updateLevel(_ loudness: Double) {
        guard isListening else { return }
        level = loudness > level ? loudness : level * 0.6 + loudness * 0.4
    }

    private func update(text: String?, finished: Bool) {
        if let text, isListening {
            transcript = needsSerbianSpelling ? SpokenSerbian.fix(text) : text
        }
        if finished {
            stop()
        }
    }

    // Uključivanje i isključivanje zvuka ume da potraje, pa ide van glavne niti: inače otvaranje razgovora zastane.
    // Jedan red čuva redosled, da isključivanje ne stigne posle novog uključivanja.

    nonisolated private static let audioQueue = DispatchQueue(label: "workfreak.audio-session", qos: .userInitiated)

    nonisolated private static func activateSession() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            audioQueue.async {
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.record, mode: .measurement, options: .duckOthers)
                    try session.setActive(true, options: .notifyOthersOnDeactivation)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    nonisolated private static func deactivateSession() {
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    // Povratni pozivi stižu sa pozadinskih niti, pa se prave van glavnog aktera.

    nonisolated private static func speechAllowed() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    nonisolated private static func installTap(
        on input: AVAudioInputNode,
        format: AVAudioFormat,
        into request: SFSpeechAudioBufferRecognitionRequest,
        onLevel: @escaping @Sendable (Double) -> Void
    ) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            onLevel(loudness(of: buffer))
        }
    }

    /// Jačina jednog komada zvuka na skali od 0 (tišina, oko -55 dB) do 1 (glasan govor, oko -15 dB).
    nonisolated private static func loudness(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(buffer.frameLength))
        let decibels = 20 * log10(Double(max(rms, 0.000_001)))
        return min(1, max(0, (decibels + 55) / 40))
    }

    nonisolated private static func recognize(
        with recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onUpdate: @escaping @Sendable (String?, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            onUpdate(result?.bestTranscription.formattedString, (result?.isFinal ?? false) || error != nil)
        }
    }

    func reset() {
        transcript = ""
    }
}
