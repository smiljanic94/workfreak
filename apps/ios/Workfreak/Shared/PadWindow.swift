import UIKit

/// Aplikacija je za iPhone, ali se pokreće i na iPad-u, u prozoru. iPadOS tada crta svoju dugmad preko prozora:
/// gore levo za zatvaranje, a dole desno za veličinu i okretanje, baš preko narandžastog dugmeta.
/// Naša dugmad se zato sklone, i to samo tamo.
enum PadWindow {
    private static let onPad = UIDevice.current.model.hasPrefix("iPad")

    static let top: CGFloat = onPad ? 34 : 0
    static let bottom: CGFloat = onPad ? 72 : 0
}
