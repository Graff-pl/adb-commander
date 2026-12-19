import Testing
@testable import AdbCommanderCore

@Test func appBundleIsReopenedWithOpenAfterTheOldProcessExits() {
	let command: RelaunchCommand = RelaunchCommand.make(
		bundlePath: "/Applications/ADB Commander.app",
		executablePath: "/Applications/ADB Commander.app/Contents/MacOS/ADBCommander",
		arguments: ["/Applications/ADB Commander.app/Contents/MacOS/ADBCommander"],
		processIdentifier: 123
	)
	#expect(command.executablePath == "/bin/sh")
	#expect(command.arguments.first == "-c")
	#expect(command.arguments.dropFirst(2) == ["sh", "123", "/usr/bin/open", "-n", "/Applications/ADB Commander.app"])
}

@Test func bareExecutableIsStartedAgainWithItsArguments() {
	let command: RelaunchCommand = RelaunchCommand.make(
		bundlePath: "/DerivedData/Build/Products/Debug",
		executablePath: "/DerivedData/Build/Products/Debug/ADBCommander",
		arguments: ["/DerivedData/Build/Products/Debug/ADBCommander", "-NSDocumentRevisionsDebugMode", "YES"],
		processIdentifier: 77
	)
	#expect(command.executablePath == "/bin/sh")
	#expect(command.arguments.dropFirst(2) == ["sh", "77", "/DerivedData/Build/Products/Debug/ADBCommander", "-NSDocumentRevisionsDebugMode", "YES"])
}

@Test func languageOverrideArgumentIsDroppedSoTheSavedLanguageWins() {
	let command: RelaunchCommand = RelaunchCommand.make(
		bundlePath: "/Products/Debug",
		executablePath: "/Products/Debug/ADBCommander",
		arguments: ["/Products/Debug/ADBCommander", "-AppleLanguages", "(pl)", "-Other", "1"],
		processIdentifier: 5
	)
	#expect(command.arguments.dropFirst(2) == ["sh", "5", "/Products/Debug/ADBCommander", "-Other", "1"])
}

@Test func relaunchScriptWaitsForTheProcessAndExecutesTheRemainingArguments() {
	let command: RelaunchCommand = RelaunchCommand.make(bundlePath: "/A.app", executablePath: "/A.app/Contents/MacOS/A", arguments: [], processIdentifier: 1)
	#expect(command.arguments[1] == "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; shift; exec \"$@\"")
}
