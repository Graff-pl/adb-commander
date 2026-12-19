public enum OpenAction: Sendable, Equatable {
	case none
	case toggleDirectory(FileItem)
	case openFiles([FileItem])
}

public enum OpenActionResolver {
	public static func resolve(_ selection: [FileItem]) -> OpenAction {
		if selection.count == 1, let item: FileItem = selection.first, item.isDirectoryLike {
			return .toggleDirectory(item)
		}
		let files: [FileItem] = openableFiles(selection)
		if files.isEmpty {
			return .none
		}
		return .openFiles(files)
	}

	public static func openableFiles(_ selection: [FileItem]) -> [FileItem] {
		return selection.filter { (item: FileItem) -> Bool in
			switch item.kind {
			case .file, .symlink(targetIsDirectory: false):
				return true
			case .directory, .symlink(targetIsDirectory: true), .other:
				return false
			}
		}
	}
}
