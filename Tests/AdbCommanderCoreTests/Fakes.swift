import Foundation
@testable import AdbCommanderCore

enum Fixture {
	static func text(_ name: String) throws -> String {
		guard let url: URL = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures") else {
			throw FileSystemError.notFound(path: name)
		}
		return try String(contentsOf: url, encoding: .utf8)
	}
}

final class FakeCommandRunner: CommandRunning, @unchecked Sendable {
	struct Call: Equatable {
		let executable: String
		let arguments: [String]
	}

	private let lock: NSLock = NSLock()
	private var pendingResults: [CommandResult]
	private var recordedCalls: [Call] = []

	init(results: [CommandResult]) {
		self.pendingResults = results
	}

	var calls: [Call] {
		return lock.withLock { () -> [Call] in recordedCalls }
	}

	func run(executable: String, arguments: [String]) async throws -> CommandResult {
		return lock.withLock { () -> CommandResult in
			recordedCalls.append(Call(executable: executable, arguments: arguments))
			if pendingResults.isEmpty {
				return CommandResult(exitCode: 0, stdout: Data(), stderr: Data())
			}
			return pendingResults.removeFirst()
		}
	}
}

enum FreePort {
	static func reserveAndRelease() throws -> UInt16 {
		let descriptor: Int32 = socket(AF_INET, SOCK_STREAM, 0)
		guard descriptor >= 0 else {
			throw FileSystemError.commandFailed(message: "socket failed")
		}
		defer {
			close(descriptor)
		}
		var address: sockaddr_in = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = 0
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		let bindResult: Int32 = withUnsafePointer(to: &address) { (pointer: UnsafePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafePointer<sockaddr>) -> Int32 in
				bind(descriptor, raw, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		guard bindResult == 0 else {
			throw FileSystemError.commandFailed(message: "bind failed")
		}
		var length: socklen_t = socklen_t(MemoryLayout<sockaddr_in>.size)
		_ = withUnsafeMutablePointer(to: &address) { (pointer: UnsafeMutablePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafeMutablePointer<sockaddr>) -> Int32 in
				getsockname(descriptor, raw, &length)
			}
		}
		return UInt16(bigEndian: address.sin_port)
	}
}

final class FakeAdbHostServer: @unchecked Sendable {
	let port: UInt16
	private let descriptor: Int32
	private let lock: NSLock = NSLock()
	private var request: String = ""
	private let finished: DispatchSemaphore = DispatchSemaphore(value: 0)

	private init(descriptor: Int32, port: UInt16) {
		self.descriptor = descriptor
		self.port = port
	}

	static func start(reply: String) throws -> FakeAdbHostServer {
		let descriptor: Int32 = socket(AF_INET, SOCK_STREAM, 0)
		var reuse: Int32 = 1
		setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
		var address: sockaddr_in = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = 0
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		_ = withUnsafePointer(to: &address) { (pointer: UnsafePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafePointer<sockaddr>) -> Int32 in
				bind(descriptor, raw, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		listen(descriptor, 1)
		var length: socklen_t = socklen_t(MemoryLayout<sockaddr_in>.size)
		_ = withUnsafeMutablePointer(to: &address) { (pointer: UnsafeMutablePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafeMutablePointer<sockaddr>) -> Int32 in
				getsockname(descriptor, raw, &length)
			}
		}
		let server: FakeAdbHostServer = FakeAdbHostServer(descriptor: descriptor, port: UInt16(bigEndian: address.sin_port))
		DispatchQueue.global().async {
			server.serveOnce(reply: reply)
		}
		return server
	}

	var receivedRequest: String {
		finished.wait()
		return lock.withLock { () -> String in request }
	}

	private func serveOnce(reply: String) {
		let client: Int32 = accept(descriptor, nil, nil)
		var buffer: [UInt8] = [UInt8](repeating: 0, count: 16)
		var received: Int = 0
		while received < 16 {
			let count: Int = buffer.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Int in
				read(client, raw.baseAddress!.advanced(by: received), 16 - received)
			}
			if count <= 0 {
				break
			}
			received += count
		}
		lock.withLock {
			request = String(decoding: buffer.prefix(received), as: UTF8.self)
		}
		let bytes: [UInt8] = Array(reply.utf8)
		_ = bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int in
			write(client, raw.baseAddress!, bytes.count)
		}
		close(client)
		close(descriptor)
		finished.signal()
	}
}

enum TempDirectory {
	static func make() throws -> String {
		let path: String = RemotePath.join(FileManager.default.temporaryDirectory.path, "adb-commander-tests/\(UUID().uuidString)")
		try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
		return path
	}
}

final class InMemoryFileSystemProvider: FileSystemProvider, @unchecked Sendable {
	private enum Entry {
		case directory
		case file(size: Int64)
		case symlink(target: String)
	}

	private let lock: NSLock = NSLock()
	private var entries: [String: Entry] = ["/": .directory]
	private let errors: [String: FileSystemError]
	private let modified: Date = Date(timeIntervalSince1970: 1_700_000_000)

	init(directories: Set<String> = [], files: [String: Int64] = [:], symlinks: [String: String] = [:], errors: [String: FileSystemError] = [:]) {
		self.errors = errors
		for directory: String in directories {
			addDirectoryWithAncestors(directory)
		}
		for (path, size): (String, Int64) in files {
			addDirectoryWithAncestors(RemotePath.parent(path))
			entries[path] = .file(size: size)
		}
		for (path, target): (String, String) in symlinks {
			addDirectoryWithAncestors(RemotePath.parent(path))
			entries[path] = .symlink(target: target)
		}
	}

	private func addDirectoryWithAncestors(_ path: String) {
		var current: String = path
		while current != "/" {
			if entries[current] == nil {
				entries[current] = .directory
			}
			current = RemotePath.parent(current)
		}
	}

	private func checkError(_ path: String) throws {
		if let error: FileSystemError = errors[path] {
			throw error
		}
	}

	private func makeItem(_ path: String, _ entry: Entry) -> FileItem {
		let name: String = RemotePath.lastComponent(path)
		switch entry {
		case .directory:
			return FileItem(path: path, name: name, kind: .directory, size: 0, modified: modified, permissions: nil)
		case .file(let size):
			return FileItem(path: path, name: name, kind: .file, size: size, modified: modified, permissions: nil)
		case .symlink(let target):
			let targetIsDirectory: Bool
			if case .directory = entries[target] {
				targetIsDirectory = true
			} else {
				targetIsDirectory = false
			}
			return FileItem(path: path, name: name, kind: .symlink(targetIsDirectory: targetIsDirectory), size: 0, modified: modified, permissions: nil)
		}
	}

	func listDirectory(_ path: String) async throws -> [FileItem] {
		try checkError(path)
		return try lock.withLock { () -> [FileItem] in
			var directory: String = path
			if case .symlink(let target) = entries[path] {
				directory = target
			}
			guard case .directory = entries[directory] else {
				throw FileSystemError.notFound(path: path)
			}
			return entries.compactMap { (entryPath: String, entry: Entry) -> FileItem? in
				guard entryPath != "/", RemotePath.parent(entryPath) == directory else {
					return nil
				}
				let item: FileItem = makeItem(entryPath, entry)
				return FileItem(path: RemotePath.join(path, item.name), name: item.name, kind: item.kind, size: item.size, modified: item.modified, permissions: nil)
			}.sorted { (left: FileItem, right: FileItem) -> Bool in left.name < right.name }
		}
	}

	func itemInfo(_ path: String) async throws -> FileItem? {
		try checkError(path)
		return lock.withLock { () -> FileItem? in
			entries[path].map { (entry: Entry) -> FileItem in makeItem(path, entry) }
		}
	}

	func createDirectory(_ path: String) async throws {
		try checkError(path)
		try lock.withLock {
			if entries[path] != nil {
				throw FileSystemError.alreadyExists(path: path)
			}
			guard case .directory = entries[RemotePath.parent(path)] else {
				throw FileSystemError.notFound(path: RemotePath.parent(path))
			}
			entries[path] = .directory
		}
	}

	func delete(_ paths: [String]) async throws {
		for path: String in paths {
			try checkError(path)
		}
		lock.withLock {
			for path: String in paths {
				for key: String in entries.keys where key == path || RemotePath.isInside(key, base: path) {
					entries[key] = nil
				}
			}
		}
	}

	func rename(_ path: String, to newName: String) async throws {
		try checkError(path)
		if newName.isEmpty || newName.contains("/") || newName == "." || newName == ".." {
			throw FileSystemError.invalidName(newName)
		}
		let target: String = RemotePath.join(RemotePath.parent(path), newName)
		try lock.withLock {
			guard entries[path] != nil else {
				throw FileSystemError.notFound(path: path)
			}
			if entries[target] != nil {
				throw FileSystemError.alreadyExists(path: target)
			}
			for key: String in entries.keys where key == path || RemotePath.isInside(key, base: path) {
				let renamed: String = target + key.dropFirst(path.count)
				entries[renamed] = entries[key]
				entries[key] = nil
			}
		}
	}

	func writeFile(_ path: String, size: Int64) throws {
		try lock.withLock {
			guard case .directory = entries[RemotePath.parent(path)] else {
				throw FileSystemError.notFound(path: RemotePath.parent(path))
			}
			entries[path] = .file(size: size)
		}
	}
}

final class FakeFileTransferrer: FileTransferring, @unchecked Sendable {
	private let local: InMemoryFileSystemProvider
	private let device: InMemoryFileSystemProvider
	private let truncatesTo: Int64?
	private let failsAt: String?
	private let failure: (any Error & Sendable)?
	private let writesPartialBeforeFailing: Bool

	init(local: InMemoryFileSystemProvider = InMemoryFileSystemProvider(), device: InMemoryFileSystemProvider = InMemoryFileSystemProvider(), truncatesTo: Int64? = nil, failsAt: String? = nil, failure: (any Error & Sendable)? = nil, writesPartialBeforeFailing: Bool = false) {
		self.local = local
		self.device = device
		self.truncatesTo = truncatesTo
		self.failsAt = failsAt
		self.failure = failure
		self.writesPartialBeforeFailing = writesPartialBeforeFailing
	}

	func push(localPath: String, remotePath: String) async throws {
		try await copy(from: local, sourcePath: localPath, to: device, targetPath: remotePath)
	}

	func pull(remotePath: String, localPath: String) async throws {
		try await copy(from: device, sourcePath: remotePath, to: local, targetPath: localPath)
	}

	private func copy(from source: InMemoryFileSystemProvider, sourcePath: String, to target: InMemoryFileSystemProvider, targetPath: String) async throws {
		if sourcePath == failsAt, let failure: any Error & Sendable = failure {
			if writesPartialBeforeFailing {
				try target.writeFile(targetPath, size: 1)
			}
			throw failure
		}
		guard let item: FileItem = try await source.itemInfo(sourcePath) else {
			throw FileSystemError.notFound(path: sourcePath)
		}
		try target.writeFile(targetPath, size: truncatesTo ?? item.size)
	}
}

extension FileItem {
	static func directory(_ path: String) -> FileItem {
		return FileItem(path: path, name: RemotePath.lastComponent(path), kind: .directory, size: 0, modified: Date(timeIntervalSince1970: 1_700_000_000), permissions: nil)
	}

	static func file(_ path: String, size: Int64) -> FileItem {
		return FileItem(path: path, name: RemotePath.lastComponent(path), kind: .file, size: size, modified: Date(timeIntervalSince1970: 1_700_000_000), permissions: nil)
	}
}

actor AskCounter {
	private let answer: ConflictChoice
	private(set) var count: Int = 0

	init(answer: ConflictChoice) {
		self.answer = answer
	}

	nonisolated var ask: @Sendable (Conflict) async -> ConflictChoice {
		return { (_: Conflict) -> ConflictChoice in
			await self.increment()
		}
	}

	private func increment() -> ConflictChoice {
		count += 1
		return answer
	}
}

struct TransferTestEnvironment {
	let service: TransferService
	let local: InMemoryFileSystemProvider
	let device: InMemoryFileSystemProvider

	static func make(localFiles: [String: Int64] = [:], deviceFiles: [String: Int64] = [:], localDirectories: Set<String> = [], deviceDirectories: Set<String> = [], transferrerTruncatesTo: Int64? = nil, transferrerFailsAt: String? = nil, failure: FileSystemError? = nil, thrownError: (any Error & Sendable)? = nil, writesPartialBeforeFailing: Bool = false) -> TransferTestEnvironment {
		let local: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: localDirectories, files: localFiles)
		let device: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: deviceDirectories, files: deviceFiles)
		let injected: (any Error & Sendable)? = failure ?? thrownError
		let transferrer: FakeFileTransferrer = FakeFileTransferrer(local: local, device: device, truncatesTo: transferrerTruncatesTo, failsAt: transferrerFailsAt, failure: injected, writesPartialBeforeFailing: writesPartialBeforeFailing)
		return TransferTestEnvironment(service: TransferService(localProvider: local, deviceProvider: device, transferrer: transferrer), local: local, device: device)
	}
}

final class ProgressRecorder: @unchecked Sendable {
	private let lock: NSLock = NSLock()
	private var values: [TransferProgress] = []

	var record: @Sendable (TransferProgress) -> Void {
		return { (progress: TransferProgress) -> Void in
			self.lock.withLock {
				self.values.append(progress)
			}
		}
	}

	var last: TransferProgress? {
		return lock.withLock { () -> TransferProgress? in values.last }
	}
}

struct FakeServerProbe: AdbServerProbing {
	let version: Int?

	func serverProtocolVersion() async throws -> Int? {
		return version
	}
}

final class CountingFileSystemProvider: FileSystemProvider, @unchecked Sendable {
	private let wrapped: any FileSystemProvider
	private let lock: NSLock = NSLock()
	private var itemInfoCount: Int = 0
	private var listCount: Int = 0

	init(wrapping: any FileSystemProvider) {
		self.wrapped = wrapping
	}

	var itemInfoCalls: Int {
		return lock.withLock { () -> Int in itemInfoCount }
	}

	var listDirectoryCalls: Int {
		return lock.withLock { () -> Int in listCount }
	}

	func listDirectory(_ path: String) async throws -> [FileItem] {
		lock.withLock {
			listCount += 1
		}
		return try await wrapped.listDirectory(path)
	}

	func itemInfo(_ path: String) async throws -> FileItem? {
		lock.withLock {
			itemInfoCount += 1
		}
		return try await wrapped.itemInfo(path)
	}

	func createDirectory(_ path: String) async throws {
		try await wrapped.createDirectory(path)
	}

	func delete(_ paths: [String]) async throws {
		try await wrapped.delete(paths)
	}

	func rename(_ path: String, to newName: String) async throws {
		try await wrapped.rename(path, to: newName)
	}
}
