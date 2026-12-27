import SwiftUI
import UIKit

/// Držanje poruke u razgovoru: tekst postaje označiv na istom mestu, ceo odjednom, a iznad njega iskoči meni sa dve ikonice.
/// Ručice skraćuju izbor. Oblačić sve vreme drži običan tekst, pa se raspored ne menja.
struct SelectedText: UIViewRepresentable {
    let text: String
    let ink: UIColor
    /// Boja ručica i oznake.
    let tint: UIColor
    var onCopy: () -> Void
    var onEnd: () -> Void

    func makeCoordinator() -> MessageMenu { MessageMenu() }

    func makeUIView(context: Context) -> UITextView {
        let view = MessageTextView()
        view.isEditable = false
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.clipsToBounds = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.textDragInteraction?.isEnabled = false
        view.tintColor = tint
        // Prelom kao kod običnog teksta, da se reči ne pomere kad oznaka stigne.
        let style = NSMutableParagraphStyle()
        style.lineBreakStrategy = .standard
        view.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: ink, .paragraphStyle: style])
        view.delegate = context.coordinator
        context.coordinator.onCopy = onCopy
        context.coordinator.onEnd = onEnd
        let menu = context.coordinator
        view.onEnd = { menu.end() }
        view.onShow = { [weak view] in
            guard let view else { return }
            view.becomeFirstResponder()
            view.selectAll(nil)
            menu.present(from: view)
        }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    static func dismantleUIView(_ view: UITextView, coordinator: MessageMenu) {
        coordinator.close()
    }
}

/// Isti meni za karticu: nema šta da se skraćuje, pa se uzima cela kao običan tekst.
struct CardMenu: UIViewRepresentable {
    let text: String
    var onCopy: () -> Void
    var onEnd: () -> Void

    func makeCoordinator() -> MessageMenu { MessageMenu() }

    func makeUIView(context: Context) -> UIView {
        let view = MessageCardView()
        view.isUserInteractionEnabled = true
        let menu = context.coordinator
        menu.whole = text
        menu.onCopy = onCopy
        menu.onEnd = onEnd
        view.onShow = { [weak view] in
            guard let view else { return }
            menu.present(from: view)
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.whole = text
    }

    static func dismantleUIView(_ view: UIView, coordinator: MessageMenu) {
        coordinator.close()
    }
}

private final class MessageTextView: UITextView {
    var onShow: (() -> Void)?
    var onEnd: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, let show = onShow else { return }
        onShow = nil
        // Tek kad SwiftUI postavi veličinu; pre toga oznaka i meni nemaju gde da stanu.
        DispatchQueue.main.async(execute: show)
    }

    override func resignFirstResponder() -> Bool {
        let done = super.resignFirstResponder()
        if done { onEnd?() }
        return done
    }
}

private final class MessageCardView: UIView {
    var onShow: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, let show = onShow else { return }
        onShow = nil
        DispatchQueue.main.async(execute: show)
    }

    /// Dugmad na kartici ispod rade kao i pre.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
}

/// Meni sa dve ikonice, kopiraj i podeli. Isti je kad ga otvori držanje i kad ga iOS vrati posle pomeranja ručica.
@MainActor
final class MessageMenu: NSObject, UITextViewDelegate, @preconcurrency UIEditMenuInteractionDelegate {
    var onCopy: (() -> Void)?
    var onEnd: (() -> Void)?
    /// Tekst kartice; kod poruke se uzima ono što je označeno.
    var whole = ""

    private weak var view: UIView?
    /// Prikaz može da nestane pre nego što radnja iz menija stigne, a deljenju treba prozor.
    private weak var window: UIWindow?
    private var interaction: UIEditMenuInteraction?
    /// Deljenje sklanja oznaku, ali to nije kraj koji treba javiti dvaput.
    private var ended = false

    func present(from view: UIView) {
        self.view = view
        window = view.window
        let interaction = UIEditMenuInteraction(delegate: self)
        view.addInteraction(interaction)
        self.interaction = interaction
        // Duga poruka počinje iznad ekrana: meni stoji iznad dela koji se vidi.
        let shown = view.seenBounds
        interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: shown.midX, y: shown.minY)))
    }

    func close() {
        interaction?.dismissMenu()
    }

    func end() {
        guard !ended else { return }
        ended = true
        interaction?.dismissMenu()
        // Poziv može da stigne usred osvežavanja prikaza.
        let done = onEnd
        DispatchQueue.main.async { done?() }
    }

    private var chosen: String {
        guard let field = view as? UITextView else { return whole }
        return (field.text as NSString).substring(with: field.selectedRange)
    }

    private var menu: UIMenu {
        let copy = UIAction(image: Self.icon("doc.on.doc", L("Kopiraj"))) { [self] _ in
            UIPasteboard.general.string = chosen
            Haptics.success()
            onCopy?()
            end()
        }
        let share = UIAction(image: Self.icon("square.and.arrow.up", L("Podeli"))) { [self] _ in
            self.share()
        }
        return UIMenu(children: [copy, share])
    }

    /// Ikonica bez natpisa; ime čita samo VoiceOver.
    private static func icon(_ symbol: String, _ label: String) -> UIImage? {
        let image = UIImage(systemName: symbol)
        image?.accessibilityLabel = label
        return image
    }

    private func share() {
        guard var top = window?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: [chosen], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view ?? top.view
        top.present(sheet, animated: true)
        end()
    }

    // MARK: Oznaka teksta

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        range.length > 0 ? menu : nil
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        // Dodir van oznake je sklanja.
        if textView.isFirstResponder, textView.selectedRange.length == 0 { end() }
    }

    // MARK: Meni

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        menu
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        view?.seenBounds ?? .null
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating) {
        // Kartica nema oznaku koja ostaje: kad se meni skloni, gotovo je. Poruka ostaje označena.
        guard !(view is UITextView) else { return }
        // Meni se sklanja i kad je radnja izabrana, a ona stiže odmah posle: isticanje čeka nju.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.end() }
    }
}

private extension UIView {
    /// Deo prikaza koji se zaista vidi u prozoru, u svojim koordinatama.
    var seenBounds: CGRect {
        guard let window else { return bounds }
        let seen = convert(window.bounds.insetBy(dx: 0, dy: 60), from: nil).intersection(bounds)
        return seen.isNull ? bounds : seen
    }
}

extension ChatCard {
    /// Kartica kao običan tekst, za kopiranje: naziv, stavke i zbir.
    var plainText: String {
        var lines = [title]
        switch kind {
        case .note:
            break
        case .sets:
            lines.append(detail)
        case .meal:
            if !frozen, rows.count > 1 {
                lines += rows.filter { $0.amount > 0 }.map { "\($0.name), \($0.amountText)\($0.unit.isEmpty ? "×" : "")" }
            }
            if frozen {
                lines.append(detail)
            } else {
                let meal = live == .saved ? meal : nil
                lines.append("\(Fmt.number(meal?.kcal ?? total(\.kcal))) kcal · " + L("P \(meal?.protein ?? total(\.protein)) g · UH \(meal?.carbs ?? total(\.carbs)) g · M \(meal?.fat ?? total(\.fat)) g"))
            }
        }
        return lines.joined(separator: "\n")
    }
}
