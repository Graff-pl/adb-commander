import Foundation
import Testing
@testable import AdbCommanderCore

@Test func listsCreatesRenamesInTempDirectory() async throws {
	let root: String = try TempDirectory.make()
	let provider: LocalFileSystemProvider = LocalFileSystemProvider()
	try await provider.createDirectory(RemotePath.join(root, "zażółć dir"))
	try Data("abc".utf8).write(to: URL(filePath: RemotePath.join(root, "a's.txt")))
	try FileManager.default.createSymbolicLink(atPath: RemotePath.join(root, "link"), withDestinationPath: RemotePath.join(root, "zażółć dir"))
	let items: [FileItem] = try await provider.listDirectory(root)
	#expect(Set(items.map(\.name)) == ["zażółć dir", "a's.txt", "link"])
	#expect(items.first { (item: FileItem) -> Bool in item.name == "a's.txt" }?.size == 3)
	#expect(items.first { (item: FileItem) -> Bool in item.name == "link" }?.kind == .symlink(targetIsDirectory: true))
	#expect(items.first { (item: FileItem) -> Bool in item.name == "zażółć dir" }?.path == RemotePath.join(root, "zażółć dir"))
	try await provider.rename(RemotePath.join(root, "a's.txt"), to: "b.txt")
	#expect(try await provider.itemInfo(RemotePath.join(root, "b.txt"))?.kind == .file)
	#expect(try await provider.itemInfo(RemotePath.join(root, "a's.txt")) == nil)
}

@Test func createDirectoryFailsWhenPathExists() async throws {
	let root: String = try TempDirectory.make()
	let provider: LocalFileSystemProvider = LocalFileSystemProvider()
	try await provider.createDirectory(RemotePath.join(root, "a"))
	await #expect(throws: FileSystemError.alreadyExists(path: RemotePath.join(root, "a"))) {
		try await provider.createDirectory(RemotePath.join(root, "a"))
	}
}

@Test func renameRejectsInvalidNamesAndExistingTargets() async throws {
	let root: String = try TempDirectory.make()
	let provider: LocalFileSystemProvider = LocalFileSystemProvider()
	try await provider.createDirectory(RemotePath.join(root, "a"))
	try await provider.createDirectory(RemotePath.join(root, "b"))
	await #expect(throws: FileSystemError.invalidName("x/y")) {
		try await provider.rename(RemotePath.join(root, "a"), to: "x/y")
	}
	await #expect(throws: FileSystemError.alreadyExists(path: RemotePath.join(root, "b"))) {
		try await provider.rename(RemotePath.join(root, "a"), to: "b")
	}
}

@Test func deleteMovesToTrash() async throws {
	let root: String = try TempDirectory.make()
	let path: String = RemotePath.join(root, "adb-commander-test-trash-\(UUID().uuidString).txt")
	try Data("x".utf8).write(to: URL(filePath: path))
	try await LocalFileSystemProvider().delete([path])
	#expect(!FileManager.default.fileExists(atPath: path))
}

@Test func listingUnreadableDirectoryThrowsPermissionDenied() async throws {
	let root: String = try TempDirectory.make()
	let locked: String = RemotePath.join(root, "locked")
	try FileManager.default.createDirectory(atPath: locked, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o000])
	await #expect(throws: FileSystemError.permissionDenied(path: locked)) {
		_ = try await LocalFileSystemProvider().listDirectory(locked)
	}
	try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked)
}
