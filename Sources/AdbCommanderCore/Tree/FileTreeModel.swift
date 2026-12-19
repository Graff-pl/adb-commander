import Foundation

@MainActor
public final class FileTreeNode {
	public fileprivate(set) var item: FileItem
	public fileprivate(set) var children: [FileTreeNode]? {
		didSet {
			sortedChildren = nil
		}
	}
	fileprivate var sortedChildren: (includesHidden: Bool, nodes: [FileTreeNode])?
	public fileprivate(set) var loadError: FileSystemError?
	public fileprivate(set) weak var parent: FileTreeNode?

	init(item: FileItem, parent: FileTreeNode?) {
		self.item = item
		self.parent = parent
	}

	public var isExpandable: Bool {
		return item.isDirectoryLike
	}
}

@MainActor
public final class FileTreeModel {
	private let provider: any FileSystemProvider
	public private(set) var root: FileTreeNode
	public var showsHiddenFiles: Bool = false

	public init(provider: any FileSystemProvider, rootPath: String) {
		self.provider = provider
		self.root = FileTreeNode(item: FileTreeModel.directoryItem(rootPath), parent: nil)
	}

	public func setRoot(_ path: String) {
		root = FileTreeNode(item: FileTreeModel.directoryItem(path), parent: nil)
	}

	public func loadChildren(of node: FileTreeNode) async {
		do {
			let items: [FileItem] = try await provider.listDirectory(node.item.path)
			node.children = items.map { (item: FileItem) -> FileTreeNode in FileTreeNode(item: item, parent: node) }
			node.loadError = nil
		} catch {
			node.children = []
			node.loadError = (error as? FileSystemError) ?? .commandFailed(message: String(describing: error))
		}
	}

	public func visibleChildren(of node: FileTreeNode) -> [FileTreeNode] {
		if let cached: (includesHidden: Bool, nodes: [FileTreeNode]) = node.sortedChildren, cached.includesHidden == showsHiddenFiles {
			return cached.nodes
		}
		let children: [FileTreeNode] = node.children ?? []
		let filtered: [FileTreeNode] = showsHiddenFiles ? children : children.filter { (child: FileTreeNode) -> Bool in !child.item.isHidden }
		let sorted: [FileTreeNode] = filtered.sorted { (left: FileTreeNode, right: FileTreeNode) -> Bool in
			if left.item.isDirectoryLike != right.item.isDirectoryLike {
				return left.item.isDirectoryLike
			}
			return left.item.name.localizedStandardCompare(right.item.name) == .orderedAscending
		}
		node.sortedChildren = (includesHidden: showsHiddenFiles, nodes: sorted)
		return sorted
	}

	public func reveal(path: String) async throws -> [FileTreeNode] {
		guard let normalized: String = RemotePath.normalize(path), RemotePath.isInside(normalized, base: root.item.path) else {
			throw FileSystemError.notFound(path: path)
		}
		var chain: [FileTreeNode] = [root]
		var current: FileTreeNode = root
		for name: String in relativeComponents(of: normalized) {
			if current.children == nil {
				await loadChildren(of: current)
			}
			if let error: FileSystemError = current.loadError {
				throw error
			}
			guard let next: FileTreeNode = current.children?.first(where: { (child: FileTreeNode) -> Bool in child.item.name == name }) else {
				throw FileSystemError.notFound(path: path)
			}
			chain.append(next)
			current = next
		}
		return chain
	}

	public func refresh(_ node: FileTreeNode) async {
		guard let existingChildren: [FileTreeNode] = node.children else {
			await loadChildren(of: node)
			return
		}
		let items: [FileItem]
		do {
			items = try await provider.listDirectory(node.item.path)
		} catch {
			node.children = []
			node.loadError = (error as? FileSystemError) ?? .commandFailed(message: String(describing: error))
			return
		}
		let existingByPath: [String: FileTreeNode] = Dictionary(existingChildren.map { (child: FileTreeNode) -> (String, FileTreeNode) in (child.item.path, child) }, uniquingKeysWith: { (first: FileTreeNode, _: FileTreeNode) -> FileTreeNode in first })
		var refreshed: [FileTreeNode] = []
		for item: FileItem in items {
			if let reused: FileTreeNode = existingByPath[item.path], reused.item.isDirectoryLike == item.isDirectoryLike {
				reused.item = item
				refreshed.append(reused)
				continue
			}
			refreshed.append(FileTreeNode(item: item, parent: node))
		}
		node.children = refreshed
		node.loadError = nil
		for child: FileTreeNode in refreshed where child.children != nil && child.item.isDirectoryLike {
			await refresh(child)
		}
	}

	public func loadedNode(atPath path: String) -> FileTreeNode? {
		guard let normalized: String = RemotePath.normalize(path), RemotePath.isInside(normalized, base: root.item.path) else {
			return nil
		}
		var current: FileTreeNode = root
		for name: String in relativeComponents(of: normalized) {
			guard let next: FileTreeNode = current.children?.first(where: { (child: FileTreeNode) -> Bool in child.item.name == name }) else {
				return nil
			}
			current = next
		}
		return current
	}

	private func relativeComponents(of normalizedPath: String) -> [String] {
		let rootCount: Int = root.item.path.split(separator: "/").count
		return normalizedPath.split(separator: "/").dropFirst(rootCount).map(String.init)
	}

	private static func directoryItem(_ path: String) -> FileItem {
		return FileItem(path: path, name: RemotePath.lastComponent(path), kind: .directory, size: 0, modified: Date(timeIntervalSince1970: 0), permissions: nil)
	}
}
