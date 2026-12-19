public struct RelaunchCommand: Equatable, Sendable {
	public static let script: String = "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; shift; exec \"$@\""

	public let executablePath: String
	public let arguments: [String]

	public static func make(bundlePath: String, executablePath: String, arguments: [String], processIdentifier: Int32) -> RelaunchCommand {
		let launch: [String]
		if bundlePath.hasSuffix(".app") {
			launch = ["/usr/bin/open", "-n", bundlePath]
		} else {
			launch = [executablePath] + passThroughArguments(Array(arguments.dropFirst()))
		}
		return RelaunchCommand(executablePath: "/bin/sh", arguments: ["-c", script, "sh", String(processIdentifier)] + launch)
	}

	private static func passThroughArguments(_ arguments: [String]) -> [String] {
		var result: [String] = []
		var index: Int = 0
		while index < arguments.count {
			if arguments[index] == "-AppleLanguages" {
				index += 2
				continue
			}
			result.append(arguments[index])
			index += 1
		}
		return result
	}
}
