import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
	case system
	case english = "en"
	case polish = "pl"

	public init(appleLanguages: [String]?) {
		guard let first: String = appleLanguages?.first else {
			self = .system
			return
		}
		let code: String = String(first.prefix { (character: Character) -> Bool in
			return character != "-" && character != "_"
		}).lowercased()
		self = AppLanguage(rawValue: code) ?? .system
	}

	public var appleLanguages: [String]? {
		switch self {
		case .system:
			return nil
		case .english, .polish:
			return [rawValue]
		}
	}
}

public struct AppLanguageStore {
	public static let appleLanguagesKey: String = "AppleLanguages"

	private let defaults: UserDefaults
	private let domainName: String

	public init(defaults: UserDefaults, domainName: String) {
		self.defaults = defaults
		self.domainName = domainName
	}

	public func load() -> AppLanguage {
		let stored: [String]? = defaults.persistentDomain(forName: domainName)?[AppLanguageStore.appleLanguagesKey] as? [String]
		return AppLanguage(appleLanguages: stored)
	}

	public func save(_ language: AppLanguage) {
		if let value: [String] = language.appleLanguages {
			defaults.set(value, forKey: AppLanguageStore.appleLanguagesKey)
		} else {
			defaults.removeObject(forKey: AppLanguageStore.appleLanguagesKey)
		}
	}
}
