import Foundation

enum KeyLanguage: String, CaseIterable {
    case english
    case spanish
    case catalan
    case polish

    var extraKey: String? {
        switch self {
        case .english, .polish: nil
        case .spanish: "ñ"
        case .catalan: "ç"
        }
    }

    var letterRows: [[String]] {
        ["qwertyuiop", "asdfghjkl" + (extraKey ?? ""), "zxcvbnm"].map { $0.map(String.init) }
    }

    var identifier: String {
        switch self {
        case .english: "en-US"
        case .spanish: "es-ES"
        case .catalan: "ca-ES"
        case .polish: "pl-PL"
        }
    }

    var tag: String {
        switch self {
        case .english: "EN"
        case .spanish: "ES"
        case .catalan: "CA"
        case .polish: "PL"
        }
    }

    var spaceTitle: String {
        switch self {
        case .english: "space"
        case .spanish: "espacio"
        case .catalan: "espai"
        case .polish: "spacja"
        }
    }

    var returnTitle: String {
        switch self {
        case .english: "return"
        case .spanish: "intro"
        case .catalan: "retorn"
        case .polish: "enter"
        }
    }

    var currency: String {
        switch self {
        case .english: "$"
        case .spanish, .catalan: "€"
        case .polish: "zł"
        }
    }

    var otherCurrency: String {
        switch self {
        case .english, .polish: "€"
        case .spanish, .catalan: "$"
        }
    }

    var textCodes: [String] {
        switch self {
        case .english: ["en"]
        case .spanish: ["es"]
        case .catalan: ["ca", "es"]
        case .polish: ["pl"]
        }
    }
}

extension KeyboardLanguage {
    func resolved(preferred: [String] = Bundle.main.preferredLocalizations + Locale.preferredLanguages) -> KeyLanguage {
        switch self {
        case .english: return .english
        case .spanish: return .spanish
        case .catalan: return .catalan
        case .polish: return .polish
        case .automatic:
            switch preferred.first.flatMap({ Locale(identifier: $0).language.languageCode?.identifier }) {
            case "es": return .spanish
            case "ca": return .catalan
            case "pl": return .polish
            default: return .english
            }
        }
    }
}
