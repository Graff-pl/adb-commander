import Foundation
import Testing
@testable import AdbCommanderCore

@Test func pushIsRefusedWhenTheAdbServerVersionChanged() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [])
	let transferrer: AdbFileTransferrer = AdbFileTransferrer(client: AdbClient(executable: "/adb", runner: runner), serial: "S1", serverGuard: AdbServerGuard(probe: FakeServerProbe(version: 40), expectedProtocolVersion: 41))
	await #expect(throws: FileSystemError.adbServerConflict(serverProtocolVersion: 40)) {
		try await transferrer.push(localPath: "/Users/k/a", remotePath: "/sdcard/a")
	}
	await #expect(throws: FileSystemError.adbServerConflict(serverProtocolVersion: 40)) {
		try await transferrer.pull(remotePath: "/sdcard/a", localPath: "/Users/k/a")
	}
	#expect(runner.calls.isEmpty)
}

@Test func pushRunsWhenTheAdbServerMatches() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [])
	let transferrer: AdbFileTransferrer = AdbFileTransferrer(client: AdbClient(executable: "/adb", runner: runner), serial: "S1", serverGuard: AdbServerGuard(probe: FakeServerProbe(version: 41), expectedProtocolVersion: 41))
	try await transferrer.push(localPath: "/Users/k/a", remotePath: "/sdcard/a")
	#expect(runner.calls.count == 1)
}
