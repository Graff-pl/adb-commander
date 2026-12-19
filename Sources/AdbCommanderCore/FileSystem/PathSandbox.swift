struct PathSandboxCheck: Sendable {
	let sandboxRoot: String
	let resolveRealPath: @Sendable (String) async throws -> String

	func verify(_ path: String) async throws {
		guard RemotePath.isInside(path, base: sandboxRoot), let normalized: String = RemotePath.normalize(path) else {
			throw FileSystemError.outsideSandbox(path: path)
		}
		if normalized == RemotePath.normalize(sandboxRoot) {
			return
		}
		let realParent: String = try await resolveRealPath(RemotePath.parent(normalized))
		let realRoot: String = try await resolveRealPath(sandboxRoot)
		guard RemotePath.isInside(realParent, base: realRoot) else {
			throw FileSystemError.outsideSandbox(path: path)
		}
	}
}

public struct PathSandboxedFileSystemProvider: FileSystemProvider {
	private let wrapped: any FileSystemProvider
	private let check: PathSandboxCheck

	public init(wrapping: any FileSystemProvider, sandboxRoot: String, resolveRealPath: @escaping @Sendable (String) async throws -> String) {
		self.wrapped = wrapping
		self.check = PathSandboxCheck(sandboxRoot: sandboxRoot, resolveRealPath: resolveRealPath)
	}

	public func listDirectory(_ path: String) async throws -> [FileItem] {
		return try await wrapped.listDirectory(path)
	}

	public func itemInfo(_ path: String) async throws -> FileItem? {
		return try await wrapped.itemInfo(path)
	}

	public func createDirectory(_ path: String) async throws {
		try await check.verify(path)
		try await wrapped.createDirectory(path)
	}

	public func delete(_ paths: [String]) async throws {
		for path: String in paths {
			try await check.verify(path)
		}
		try await wrapped.delete(paths)
	}

	public func rename(_ path: String, to newName: String) async throws {
		try await check.verify(path)
		try await check.verify(RemotePath.join(RemotePath.parent(path), newName))
		try await wrapped.rename(path, to: newName)
	}
}

public struct PathSandboxedFileTransferrer: FileTransferring {
	private let wrapped: any FileTransferring
	private let check: PathSandboxCheck

	public init(wrapping: any FileTransferring, remoteSandboxRoot: String, resolveRealPath: @escaping @Sendable (String) async throws -> String) {
		self.wrapped = wrapping
		self.check = PathSandboxCheck(sandboxRoot: remoteSandboxRoot, resolveRealPath: resolveRealPath)
	}

	public func push(localPath: String, remotePath: String) async throws {
		try await check.verify(remotePath)
		try await wrapped.push(localPath: localPath, remotePath: remotePath)
	}

	public func pull(remotePath: String, localPath: String) async throws {
		try await wrapped.pull(remotePath: remotePath, localPath: localPath)
	}
}
