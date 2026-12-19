import Foundation
import Testing
@testable import AdbCommanderCore

@Test func cacheMapsRemotePathUnderSerialDirectory() throws {
	let cache: RemoteFileCache = RemoteFileCache(rootDirectory: "/tmp/cache/123")
	#expect(try cache.localPath(serial: "RZGL41G21GK", remotePath: "/sdcard/Download/notes.txt") == "/tmp/cache/123/RZGL41G21GK/sdcard/Download/notes.txt")
	#expect(try cache.localPath(serial: "192.168.1.5:5555", remotePath: "/sdcard/a.txt") == "/tmp/cache/123/192.168.1.5:5555/sdcard/a.txt")
}

@Test func cacheNormalizesRemotePathAndSanitizesSerial() throws {
	let cache: RemoteFileCache = RemoteFileCache(rootDirectory: "/tmp/cache/123")
	#expect(try cache.localPath(serial: "a/b", remotePath: "/sdcard/./x/../a.txt") == "/tmp/cache/123/a_b/sdcard/a.txt")
	#expect(try cache.localPath(serial: "..", remotePath: "/sdcard/a.txt") == "/tmp/cache/123/_/sdcard/a.txt")
}

@Test func cacheRejectsPathsThatEscapeOrNameNoFile() {
	let cache: RemoteFileCache = RemoteFileCache(rootDirectory: "/tmp/cache/123")
	#expect(throws: FileSystemError.invalidName("/../etc/passwd")) {
		try cache.localPath(serial: "S", remotePath: "/../etc/passwd")
	}
	#expect(throws: FileSystemError.invalidName("relative.txt")) {
		try cache.localPath(serial: "S", remotePath: "relative.txt")
	}
	#expect(throws: FileSystemError.invalidName("/")) {
		try cache.localPath(serial: "S", remotePath: "/")
	}
}

@Test func preparingLocalPathCreatesParentDirectories() throws {
	let root: String = FileManager.default.temporaryDirectory.appending(path: "RemoteFileCacheTests-\(UUID().uuidString)").path(percentEncoded: false)
	defer {
		try? FileManager.default.removeItem(atPath: root)
	}
	let cache: RemoteFileCache = RemoteFileCache(rootDirectory: root)
	let path: String = try cache.prepareLocalPath(serial: "S", remotePath: "/sdcard/Download/a.txt")
	var isDirectory: ObjCBool = false
	#expect(FileManager.default.fileExists(atPath: RemotePath.parent(path), isDirectory: &isDirectory) && isDirectory.boolValue)
	try cache.removeAll()
	#expect(!FileManager.default.fileExists(atPath: root))
}

@Test func staleSessionDirectoriesAreThoseOfDeadProcesses() throws {
	let base: String = FileManager.default.temporaryDirectory.appending(path: "RemoteFileCacheTests-\(UUID().uuidString)").path(percentEncoded: false)
	defer {
		try? FileManager.default.removeItem(atPath: base)
	}
	for name: String in ["100", "200", "300", "notes"] {
		try FileManager.default.createDirectory(atPath: RemotePath.join(base, name), withIntermediateDirectories: true)
	}
	let removed: [String] = try RemoteFileCache.removeStaleSessions(in: base, currentProcess: 300) { (pid: Int32) -> Bool in pid == 200 }
	#expect(removed == ["100"])
	#expect(try FileManager.default.contentsOfDirectory(atPath: base).sorted() == ["200", "300", "notes"])
}

@Test func sessionCacheUsesProcessIdentifierDirectory() {
	let cache: RemoteFileCache = RemoteFileCache.session(baseDirectory: "/tmp/base", processIdentifier: 42)
	#expect(cache.rootDirectory == "/tmp/base/42")
}
