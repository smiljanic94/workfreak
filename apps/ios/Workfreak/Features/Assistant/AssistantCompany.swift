import Foundation

/// Firma kojoj idu podaci kad korisnik unese svoj ključ. Porodični server radi samo sa firmom Anthropic.
enum AssistantCompany: String, CaseIterable {
    case anthropic, openai

    /// Kome idu podaci: piše u pristanku i u stanju veze.
    var name: String {
        switch self {
        case .anthropic: return "Anthropic"
        case .openai: return "OpenAI"
        }
    }

    /// Ime po kom je ljudi prepoznaju, za birač.
    var title: String {
        switch self {
        case .anthropic: return "Claude"
        case .openai: return "OpenAI"
        }
    }

    var provider: any AssistantProvider {
        switch self {
        case .anthropic: return ClaudeProvider()
        case .openai: return OpenAIProvider()
        }
    }

    var privacyPolicy: URL {
        switch self {
        case .anthropic: return URL(string: "https://www.anthropic.com/legal/privacy")!
        case .openai: return URL(string: "https://openai.com/policies/privacy-policy/")!
        }
    }

    /// Da ključ jedne firme ne ode drugoj. Administratorski ključ upravlja celom organizacijom, a ne može da zove model.
    /// Isti uslov je na sajtu, u KeyCode.tsx.
    func accepts(_ key: String) -> Bool {
        guard key.wholeMatch(of: /sk-[A-Za-z0-9_-]{20,300}/) != nil,
              !key.hasPrefix("sk-ant-admin"), !key.hasPrefix("sk-admin-") else { return false }
        return key.hasPrefix("sk-ant-") == (self == .anthropic)
    }
}
