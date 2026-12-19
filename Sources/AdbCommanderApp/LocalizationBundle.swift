import Foundation

extension Bundle {
	static let localization: Bundle = LocalizationBundle.resolve()
}

enum LocalizationBundle {
	static let resourceBundleName: String = "ADBCommander_AdbCommanderApp.bundle"

	static func resolve() -> Bundle {
		if Bundle.main.localizations.contains("pl") {
			return Bundle.main
		}
		guard let resources: Bundle = findResourceBundle() else {
			return Bundle.main
		}
		let preferences: [String] = UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? Locale.preferredLanguages
		guard let chosen: String = Bundle.preferredLocalizations(from: resources.localizations, forPreferences: preferences).first,
			let path: String = resources.path(forResource: chosen, ofType: "lproj"),
			let localized: Bundle = Bundle(path: path) else {
			return resources
		}
		return localized
	}

	private static func findResourceBundle() -> Bundle? {
		let directories: [URL] = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()].compactMap { (url: URL?) -> URL? in
			return url
		}
		for directory: URL in directories {
			if let bundle: Bundle = Bundle(url: directory.appending(path: resourceBundleName)) {
				return bundle
			}
		}
		return nil
	}
}
