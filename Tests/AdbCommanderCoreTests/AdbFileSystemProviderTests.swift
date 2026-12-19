import Foundation
import Testing
@testable import AdbCommanderCore

private func makeProvider(_ results: [CommandResult]) -> (AdbFileSystemProvider, FakeCommandRunner) {
	let runner: FakeCommandRunner = FakeCommandRunner(results: results)
	return (AdbFileSystemProvider(client: AdbClient(executable: "/x/adb", runner: runner), serial: "S1"), runner)
}

@Test func deleteBuildsQuotedRmScript() async throws {
	let (provider, runner): (AdbFileSystemProvider, FakeCommandRunner) = makeProvider([CommandResult(exitCode: 0, stdout: Data(), stderr: Data())])
	try await provider.delete(["/sdcard/a b", "/sdcard/it's"])
	#expect(runner.calls.first?.arguments == ["-s", "S1", "shell", "rm -rf -- '/sdcard/a b' '/sdcard/it'\\''s'"])
}

@Test func listingPermissionDeniedMapsToError() async throws {
	let (provider, _): (AdbFileSystemProvider, FakeCommandRunner) = makeProvider([CommandResult(exitCode: 1, stdout: Data(), stderr: Data("find: /data/: Permission denied\n".utf8))])
	await #expect(throws: FileSystemError.permissionDenied(path: "/data")) {
		_ = try await provider.listDirectory("/data")
	}
}

@Test func listingWithPartiallyUnreadableEntriesReturnsRecords() async throws {
	let stdout: String = "@@41ed 4096 1700000000 drwxr-xr-x /system\n@@a1a4 21 1640995200 lrw-r--r-- /sdcard\n@L45f8 /sdcard\n"
	let (provider, runner): (AdbFileSystemProvider, FakeCommandRunner) = makeProvider([CommandResult(exitCode: 1, stdout: Data(stdout.utf8), stderr: Data("find: '/init': Permission denied\n".utf8))])
	let items: [FileItem] = try await provider.listDirectory("/")
	#expect(items.map(\.name) == ["system", "sdcard"])
	#expect(runner.calls.first?.arguments == ["-s", "S1", "shell", DeviceListingCommand.listScript(directory: "/")])
}

@Test func itemInfoReturnsNilForMissingPath() async throws {
	let (provider, _): (AdbFileSystemProvider, FakeCommandRunner) = makeProvider([CommandResult(exitCode: 1, stdout: Data(), stderr: Data("stat: '/sdcard/nope': No such file or directory\n".utf8))])
	#expect(try await provider.itemInfo("/sdcard/nope") == nil)
}

@Test func createDirectoryAndRenameScripts() async throws {
	let (provider, runner): (AdbFileSystemProvider, FakeCommandRunner) = makeProvider([
		CommandResult(exitCode: 0, stdout: Data(), stderr: Data()),
		CommandResult(exitCode: 1, stdout: Data(), stderr: Data("File exists\n".utf8)),
	])
	try await provider.createDirectory("/sdcard/new dir")
	await #expect(throws: FileSystemError.alreadyExists(path: "/sdcard/b")) {
		try await provider.rename("/sdcard/a", to: "b")
	}
	#expect(runner.calls.map(\.arguments) == [
		["-s", "S1", "shell", "[ -e '/sdcard/new dir' ] && { echo 'File exists' >&2; exit 1; }; mkdir -p -- '/sdcard/new dir'"],
		["-s", "S1", "shell", "[ -e '/sdcard/b' ] && { echo 'File exists' >&2; exit 1; }; mv -- '/sdcard/a' '/sdcard/b'"],
	])
}

@Test func renameRejectsInvalidNameWithoutCallingAdb() async throws {
	let (provider, runner): (AdbFileSystemProvider, FakeCommandRunner) = makeProvider([])
	await #expect(throws: FileSystemError.invalidName("..")) {
		try await provider.rename("/sdcard/a", to: "..")
	}
	#expect(runner.calls.isEmpty)
}
