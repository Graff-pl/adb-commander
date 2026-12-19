import Testing
@testable import AdbCommanderCore

@Test func locatorOrderAndDedupe() {
	let existing: Set<String> = ["/opt/sdk/platform-tools/adb", "/Users/k/Library/Android/sdk/platform-tools/adb", "/opt/homebrew/bin/adb", "/App/Contents/Helpers/adb"]
	let locator: AdbExecutableLocator = AdbExecutableLocator(
		overridePath: nil,
		environment: ["ANDROID_HOME": "/opt/sdk"],
		homeDirectory: "/Users/k",
		bundledPath: "/App/Contents/Helpers/adb",
		isExecutable: { (path: String) -> Bool in existing.contains(path) },
		resolveRealPath: { (path: String) -> String in path == "/opt/homebrew/bin/adb" ? "/opt/sdk/platform-tools/adb" : path }
	)
	#expect(locator.candidates() == ["/opt/sdk/platform-tools/adb", "/Users/k/Library/Android/sdk/platform-tools/adb", "/App/Contents/Helpers/adb"])
}

@Test func locatorPutsOverrideFirst() {
	let locator: AdbExecutableLocator = AdbExecutableLocator(
		overridePath: "/custom/adb",
		environment: [:],
		homeDirectory: "/Users/k",
		bundledPath: "/App/Contents/Helpers/adb",
		isExecutable: { (_: String) -> Bool in true },
		resolveRealPath: { (path: String) -> String in path }
	)
	#expect(locator.candidates() == ["/custom/adb", "/Users/k/Library/Android/sdk/platform-tools/adb", "/opt/homebrew/bin/adb", "/usr/local/bin/adb", "/App/Contents/Helpers/adb"])
}
