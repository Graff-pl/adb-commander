import AdbCommanderCore
import AppKit

@MainActor
enum AppRelauncher {
	static var languageStore: AppLanguageStore {
		let domainName: String = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
		return AppLanguageStore(defaults: UserDefaults.standard, domainName: domainName)
	}

	static func relaunch() throws {
		let command: RelaunchCommand = RelaunchCommand.make(
			bundlePath: Bundle.main.bundlePath,
			executablePath: Bundle.main.executablePath ?? CommandLine.arguments[0],
			arguments: CommandLine.arguments,
			processIdentifier: ProcessInfo.processInfo.processIdentifier
		)
		let process: Process = Process()
		process.executableURL = URL(fileURLWithPath: command.executablePath)
		process.arguments = command.arguments
		process.standardInput = FileHandle.nullDevice
		process.standardOutput = FileHandle.nullDevice
		process.standardError = FileHandle.nullDevice
		try process.run()
		NSApplication.shared.terminate(nil)
	}
}
