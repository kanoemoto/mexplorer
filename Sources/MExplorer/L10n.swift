import Foundation
import Observation

/// 앱 내 표시 언어 관리. 기본값은 영어이며 선택은 UserDefaults에 저장된다.
@MainActor
@Observable
final class L10n {
    static let shared = L10n()

    static let supported: [(code: String, name: String)] = [
        ("en", "English"),
        ("ko", "한국어"),
        ("ja", "日本語"),
        ("de", "Deutsch"),
        ("es", "Español"),
    ]

    private static let defaultsKey = "appLanguage"

    var code: String {
        didSet {
            UserDefaults.standard.set(code, forKey: Self.defaultsKey)
            bundle = Self.bundle(for: code)
        }
    }
    private(set) var bundle: Bundle

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.defaultsKey) ?? "en"
        code = saved
        bundle = Self.bundle(for: saved)
    }

    private static func bundle(for code: String) -> Bundle {
        if let path = Bundle.module.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .module
    }

    func t(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

@MainActor
func L(_ key: String) -> String {
    L10n.shared.t(key)
}

@MainActor
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L10n.shared.t(key), arguments: args)
}
