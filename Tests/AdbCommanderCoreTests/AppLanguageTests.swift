import Foundation
import Testing
@testable import AdbCommanderCore

@Test func languageIsReadFromTheFirstPreferredLanguage() {
	#expect(AppLanguage(appleLanguages: ["pl"]) == .polish)
	#expect(AppLanguage(appleLanguages: ["pl-PL", "en"]) == .polish)
	#expect(AppLanguage(appleLanguages: ["en"]) == .english)
	#expect(AppLanguage(appleLanguages: ["en-GB", "pl"]) == .english)
	#expect(AppLanguage(appleLanguages: ["de"]) == .system)
	#expect(AppLanguage(appleLanguages: []) == .system)
	#expect(AppLanguage(appleLanguages: nil) == .system)
}

@Test func languageMapsToAppleLanguagesValue() {
	#expect(AppLanguage.system.appleLanguages == nil)
	#expect(AppLanguage.english.appleLanguages == ["en"])
	#expect(AppLanguage.polish.appleLanguages == ["pl"])
}

@Test func storeSavesAndClearsTheAppOnlyLanguage() throws {
	let domainName: String = "AppLanguageTests-\(UUID().uuidString)"
	let defaults: UserDefaults = try #require(UserDefaults(suiteName: domainName))
	defer {
		defaults.removePersistentDomain(forName: domainName)
	}
	let store: AppLanguageStore = AppLanguageStore(defaults: defaults, domainName: domainName)
	#expect(store.load() == .system)
	store.save(.polish)
	#expect(store.load() == .polish)
	#expect(defaults.persistentDomain(forName: domainName)?["AppleLanguages"] as? [String] == ["pl"])
	store.save(.english)
	#expect(store.load() == .english)
	store.save(.system)
	#expect(store.load() == .system)
	#expect(defaults.persistentDomain(forName: domainName)?["AppleLanguages"] == nil)
}
