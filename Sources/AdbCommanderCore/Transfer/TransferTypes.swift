public enum PanelSide: Sendable, Hashable {
	case local
	case device

	public var opposite: PanelSide {
		switch self {
		case .local:
			return .device
		case .device:
			return .local
		}
	}
}

public enum TransferKind: Sendable, Hashable {
	case copy
	case move
}

public struct TransferRequest: Sendable, Equatable {
	public let kind: TransferKind
	public let from: PanelSide
	public let sources: [FileItem]
	public let targetDirectory: String

	public init(kind: TransferKind, from: PanelSide, sources: [FileItem], targetDirectory: String) {
		self.kind = kind
		self.from = from
		self.sources = sources
		self.targetDirectory = targetDirectory
	}
}

public struct TransferStep: Sendable, Equatable {
	public enum Action: Sendable, Equatable {
		case makeDirectory
		case copyFile(size: Int64)
		case skipSymlink
	}

	public let action: Action
	public let sourcePath: String
	public let targetPath: String
	public let topLevelIndex: Int

	public init(action: Action, sourcePath: String, targetPath: String, topLevelIndex: Int) {
		self.action = action
		self.sourcePath = sourcePath
		self.targetPath = targetPath
		self.topLevelIndex = topLevelIndex
	}
}

public struct TransferPlan: Sendable, Equatable {
	public let steps: [TransferStep]
	public let totalFiles: Int
	public let totalBytes: Int64

	public init(steps: [TransferStep], totalFiles: Int, totalBytes: Int64) {
		self.steps = steps
		self.totalFiles = totalFiles
		self.totalBytes = totalBytes
	}
}

public struct TransferProgress: Sendable, Equatable {
	public let currentPath: String
	public let filesDone: Int
	public let totalFiles: Int
	public let bytesDone: Int64
	public let totalBytes: Int64

	public init(currentPath: String, filesDone: Int, totalFiles: Int, bytesDone: Int64, totalBytes: Int64) {
		self.currentPath = currentPath
		self.filesDone = filesDone
		self.totalFiles = totalFiles
		self.bytesDone = bytesDone
		self.totalBytes = totalBytes
	}
}

public struct TransferFailure: Sendable, Equatable {
	public let path: String
	public let error: FileSystemError

	public init(path: String, error: FileSystemError) {
		self.path = path
		self.error = error
	}
}

public struct TransferReport: Sendable, Equatable {
	public let completedFiles: Int
	public let skippedPaths: [String]
	public let failures: [TransferFailure]
	public let deletedSources: [String]
	public let wasCancelled: Bool

	public init(completedFiles: Int, skippedPaths: [String], failures: [TransferFailure], deletedSources: [String], wasCancelled: Bool) {
		self.completedFiles = completedFiles
		self.skippedPaths = skippedPaths
		self.failures = failures
		self.deletedSources = deletedSources
		self.wasCancelled = wasCancelled
	}
}
