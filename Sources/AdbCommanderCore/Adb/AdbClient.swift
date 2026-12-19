public struct AdbClient: Sendable {
	public let executable: String
	private let runner: any CommandRunning

	public init(executable: String, runner: any CommandRunning) {
		self.executable = executable
		self.runner = runner
	}

	public func version() async throws -> AdbVersion {
		let result: CommandResult = try await runChecked(["version"], path: nil)
		guard let version: AdbVersion = AdbOutputParser.parseVersion(result.stdoutText) else {
			throw FileSystemError.commandFailed(message: "Unrecognized adb version output: \(result.stdoutText)")
		}
		return version
	}

	public func devices() async throws -> [AdbDevice] {
		let result: CommandResult = try await runChecked(["devices", "-l"], path: nil)
		return AdbOutputParser.parseDevices(result.stdoutText)
	}

	public func shell(serial: String, script: String) async throws -> CommandResult {
		let result: CommandResult = try await runner.run(executable: executable, arguments: ["-s", serial, "shell", script])
		if result.exitCode != 0 && AdbOutputParser.isTransportError(result.stderrText) {
			throw AdbOutputParser.mapError(stderr: result.stderrText, path: nil)
		}
		return result
	}

	public func push(serial: String, localPath: String, remotePath: String) async throws {
		_ = try await runChecked(["-s", serial, "push", localPath, remotePath], path: remotePath)
	}

	public func pull(serial: String, remotePath: String, localPath: String) async throws {
		_ = try await runChecked(["-s", serial, "pull", "-a", remotePath, localPath], path: remotePath)
	}

	public func killServer() async throws {
		_ = try await runChecked(["kill-server"], path: nil)
	}

	public func startServer() async throws {
		_ = try await runChecked(["start-server"], path: nil)
	}

	private func runChecked(_ arguments: [String], path: String?) async throws -> CommandResult {
		let result: CommandResult = try await runner.run(executable: executable, arguments: arguments)
		if result.exitCode != 0 {
			throw AdbOutputParser.mapError(stderr: result.stderrText.isEmpty ? result.stdoutText : result.stderrText, path: path)
		}
		return result
	}
}
