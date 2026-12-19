import Foundation

enum AppSettings {
	static let adbPathOverrideKey: String = "adbPathOverride"
	static let localRootPathKey: String = "localRootPath"
	static let selectedSerialKey: String = "selectedSerial"

	static var adbPathOverride: String? {
		get {
			let value: String? = UserDefaults.standard.string(forKey: adbPathOverrideKey)
			if let value: String = value, !value.isEmpty {
				return value
			}
			return nil
		}
		set {
			UserDefaults.standard.set(newValue, forKey: adbPathOverrideKey)
		}
	}

	static var localRootPath: String {
		get {
			return UserDefaults.standard.string(forKey: localRootPathKey) ?? NSHomeDirectory()
		}
		set {
			UserDefaults.standard.set(newValue, forKey: localRootPathKey)
		}
	}

	static var selectedSerial: String? {
		get {
			return UserDefaults.standard.string(forKey: selectedSerialKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: selectedSerialKey)
		}
	}
}
