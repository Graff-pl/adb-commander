import Foundation

public enum FileItemKind: Sendable, Hashable {
	case file
	case directory
	case symlink(targetIsDirectory: Bool)
	case other
}

public struct FileItem: Sendable, Hashable {
	public let path: String
	public let name: String
	public let kind: FileItemKind
	public let size: Int64
	public let modified: Date
	public let permissions: String?

	public init(path: String, name: String, kind: FileItemKind, size: Int64, modified: Date, permissions: String?) {
		self.path = path
		self.name = name
		self.kind = kind
		self.size = size
		self.modified = modified
		self.permissions = permissions
	}

	public var isDirectoryLike: Bool {
		switch kind {
		case .directory, .symlink(targetIsDirectory: true):
			return true
		case .file, .symlink(targetIsDirectory: false), .other:
			return false
		}
	}

	public var isHidden: Bool {
		return name.hasPrefix(".")
	}
}
