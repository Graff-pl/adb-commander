public enum SelectionNormalizer {
	public static func normalize(_ items: [FileItem]) -> [FileItem] {
		let directoryPaths: [String] = items.filter(\.isDirectoryLike).map(\.path)
		return items.filter { (item: FileItem) -> Bool in
			!directoryPaths.contains { (directory: String) -> Bool in directory != item.path && RemotePath.isInside(item.path, base: directory) }
		}
	}
}
