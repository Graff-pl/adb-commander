import Foundation

public enum RemoteEditConflict: Sendable, Equatable {
	case remoteModified
	case remoteDeleted
}

public enum RemoteEditConflictChoice: Sendable, Equatable {
	case upload
	case keepRemote
}

public enum RemoteSyncOutcome: Sendable, Equatable {
	case unchanged
	case pending
	case uploaded
	case keptRemote
}

struct FileFingerprint: Sendable, Equatable {
	let size: Int64
	let modified: Date

	init(item: FileItem) {
		self.size = item.size
		self.modified = item.modified
	}
}

public actor RemoteEditSync {
	public nonisolated let remotePath: String
	public nonisolated let localPath: String
	private let localProvider: any FileSystemProvider
	private let deviceProvider: any FileSystemProvider
	private let transferrer: any FileTransferring
	private var remoteBaseline: FileFingerprint?
	private var localBaseline: FileFingerprint?
	private var lastObserved: FileFingerprint?

	public init(remotePath: String, localPath: String, localProvider: any FileSystemProvider, deviceProvider: any FileSystemProvider, transferrer: any FileTransferring) {
		self.remotePath = remotePath
		self.localPath = localPath
		self.localProvider = localProvider
		self.deviceProvider = deviceProvider
		self.transferrer = transferrer
	}

	public func download() async throws {
		guard let remote: FileItem = try await deviceProvider.itemInfo(remotePath) else {
			throw FileSystemError.notFound(path: remotePath)
		}
		try await transferrer.pull(remotePath: remotePath, localPath: localPath)
		guard let local: FileItem = try await localProvider.itemInfo(localPath), local.size == remote.size else {
			throw FileSystemError.verificationFailed(path: localPath)
		}
		remoteBaseline = FileFingerprint(item: remote)
		localBaseline = FileFingerprint(item: local)
		lastObserved = nil
	}

	public func reopen() async throws -> Bool {
		guard let local: FileItem = try await localProvider.itemInfo(localPath), FileFingerprint(item: local) == localBaseline else {
			return false
		}
		guard let remote: FileItem = try await deviceProvider.itemInfo(remotePath), FileFingerprint(item: remote) != remoteBaseline else {
			return false
		}
		try await download()
		return true
	}

	public func syncIfChanged(askConflict: @escaping @Sendable (RemoteEditConflict) async -> RemoteEditConflictChoice) async throws -> RemoteSyncOutcome {
		guard let local: FileItem = try await localProvider.itemInfo(localPath) else {
			lastObserved = nil
			return .unchanged
		}
		let current: FileFingerprint = FileFingerprint(item: local)
		if current == localBaseline {
			lastObserved = nil
			return .unchanged
		}
		if current != lastObserved {
			lastObserved = current
			return .pending
		}
		localBaseline = current
		lastObserved = nil
		let remote: FileItem? = try await deviceProvider.itemInfo(remotePath)
		if let conflict: RemoteEditConflict = detectConflict(remote) {
			if await askConflict(conflict) == .keepRemote {
				return .keptRemote
			}
		}
		try await transferrer.push(localPath: localPath, remotePath: remotePath)
		guard let uploaded: FileItem = try await deviceProvider.itemInfo(remotePath), uploaded.size == current.size else {
			throw FileSystemError.verificationFailed(path: remotePath)
		}
		remoteBaseline = FileFingerprint(item: uploaded)
		return .uploaded
	}

	private func detectConflict(_ remote: FileItem?) -> RemoteEditConflict? {
		guard let remote: FileItem = remote else {
			return .remoteDeleted
		}
		if FileFingerprint(item: remote) != remoteBaseline {
			return .remoteModified
		}
		return nil
	}
}
