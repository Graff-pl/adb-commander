import Testing
@testable import AdbCommanderCore

@Test func sandboxRejectsWritesOutsideRootBeforeCallingWrapped() async throws {
	let inner: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard", "/sdcard/adb-commander-test", "/sdcard/DCIM"])
	let guarded: PathSandboxedFileSystemProvider = PathSandboxedFileSystemProvider(wrapping: inner, sandboxRoot: "/sdcard/adb-commander-test", resolveRealPath: { (path: String) -> String in path })
	await #expect(throws: FileSystemError.outsideSandbox(path: "/sdcard/DCIM")) {
		try await guarded.delete(["/sdcard/DCIM"])
	}
	await #expect(throws: FileSystemError.outsideSandbox(path: "/sdcard/adb-commander-test/../DCIM")) {
		try await guarded.delete(["/sdcard/adb-commander-test/../DCIM"])
	}
	await #expect(throws: FileSystemError.outsideSandbox(path: "/sdcard/DCIM")) {
		try await guarded.rename("/sdcard/DCIM", to: "x")
	}
	#expect(try await inner.itemInfo("/sdcard/DCIM") != nil)
	try await guarded.createDirectory("/sdcard/adb-commander-test/ok")
	#expect(try await inner.itemInfo("/sdcard/adb-commander-test/ok")?.kind == .directory)
}

@Test func sandboxRejectsSymlinkEscape() async throws {
	let inner: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard/adb-commander-test/link"])
	let guarded: PathSandboxedFileSystemProvider = PathSandboxedFileSystemProvider(wrapping: inner, sandboxRoot: "/sdcard/adb-commander-test", resolveRealPath: { (path: String) -> String in path.hasPrefix("/sdcard/adb-commander-test/link") ? "/sdcard/DCIM" : path })
	await #expect(throws: FileSystemError.outsideSandbox(path: "/sdcard/adb-commander-test/link/x")) {
		try await guarded.createDirectory("/sdcard/adb-commander-test/link/x")
	}
}

@Test func sandboxedTransferrerChecksPushTarget() async throws {
	let guarded: PathSandboxedFileTransferrer = PathSandboxedFileTransferrer(wrapping: FakeFileTransferrer(), remoteSandboxRoot: "/sdcard/adb-commander-test", resolveRealPath: { (path: String) -> String in path })
	await #expect(throws: FileSystemError.outsideSandbox(path: "/sdcard/x.txt")) {
		try await guarded.push(localPath: "/tmp/x.txt", remotePath: "/sdcard/x.txt")
	}
}
