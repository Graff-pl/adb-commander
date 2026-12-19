import Foundation
import Testing
@testable import AdbCommanderCore

@Test func runnerTerminatesProcessOnCancel() async throws {
	let runner: ProcessCommandRunner = ProcessCommandRunner()
	let task: Task<CommandResult, Error> = Task {
		try await runner.run(executable: "/bin/sleep", arguments: ["30"])
	}
	try await Task.sleep(for: .milliseconds(200))
	task.cancel()
	let clock: ContinuousClock = ContinuousClock()
	let start: ContinuousClock.Instant = clock.now
	await #expect(throws: CancellationError.self) {
		_ = try await task.value
	}
	#expect(clock.now - start < .seconds(5))
}

@Test func runnerHandlesLargeOutputWithoutDeadlock() async throws {
	let result: CommandResult = try await ProcessCommandRunner().run(executable: "/usr/bin/head", arguments: ["-c", "5000000", "/dev/zero"])
	#expect(result.exitCode == 0)
	#expect(result.stdout.count == 5_000_000)
}

@Test func runnerCapturesStderrAndExitCode() async throws {
	let result: CommandResult = try await ProcessCommandRunner().run(executable: "/bin/ls", arguments: ["/nonexistent-path-for-test"])
	#expect(result.exitCode != 0)
	#expect(result.stderrText.contains("No such file or directory"))
}
