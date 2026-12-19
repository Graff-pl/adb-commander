import Foundation
import Testing
@testable import AdbCommanderCore

@Test func pullPassesPreserveFlagAndArgumentsUnshelled() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [CommandResult(exitCode: 0, stdout: Data(), stderr: Data())])
	let client: AdbClient = AdbClient(executable: "/x/adb", runner: runner)
	try await client.pull(serial: "S1", remotePath: "/sdcard/a b's.jpg", localPath: "/Users/u/a b's.jpg")
	#expect(runner.calls == [FakeCommandRunner.Call(executable: "/x/adb", arguments: ["-s", "S1", "pull", "-a", "/sdcard/a b's.jpg", "/Users/u/a b's.jpg"])])
}

@Test func pushFailureMapsStderr() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [CommandResult(exitCode: 1, stdout: Data(), stderr: Data("adb: error: failed to copy: remote couldn't create file: No space left on device\n".utf8))])
	let client: AdbClient = AdbClient(executable: "/x/adb", runner: runner)
	await #expect(throws: FileSystemError.noSpace(path: "/sdcard/a")) {
		try await client.push(serial: "S1", localPath: "/tmp/a", remotePath: "/sdcard/a")
	}
	#expect(runner.calls.first?.arguments == ["-s", "S1", "push", "/tmp/a", "/sdcard/a"])
}

@Test func shellReturnsNonZeroResultButThrowsOnTransportError() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [
		CommandResult(exitCode: 1, stdout: Data("x".utf8), stderr: Data("find: '/init': Permission denied\n".utf8)),
		CommandResult(exitCode: 1, stdout: Data(), stderr: Data("adb: device 'S1' not found\n".utf8)),
	])
	let client: AdbClient = AdbClient(executable: "/x/adb", runner: runner)
	let result: CommandResult = try await client.shell(serial: "S1", script: "ls")
	#expect(result.exitCode == 1)
	#expect(result.stdoutText == "x")
	await #expect(throws: FileSystemError.deviceDisconnected) {
		_ = try await client.shell(serial: "S1", script: "ls")
	}
	#expect(runner.calls.first?.arguments == ["-s", "S1", "shell", "ls"])
}

@Test func devicesAndVersionUseExpectedArguments() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [
		CommandResult(exitCode: 0, stdout: Data("List of devices attached\nS1 device model:X\n".utf8), stderr: Data()),
		CommandResult(exitCode: 0, stdout: Data("Android Debug Bridge version 1.0.41\nVersion 37.0.0-1\n".utf8), stderr: Data()),
	])
	let client: AdbClient = AdbClient(executable: "/x/adb", runner: runner)
	#expect(try await client.devices() == [AdbDevice(serial: "S1", state: .device, model: "X")])
	#expect(try await client.version() == AdbVersion(protocolVersion: 41, release: "37.0.0-1"))
	#expect(runner.calls.map(\.arguments) == [["devices", "-l"], ["version"]])
}
