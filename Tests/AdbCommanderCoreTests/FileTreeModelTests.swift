import Testing
@testable import AdbCommanderCore

@MainActor @Test func sortsFoldersFirstAndHidesDotFiles() async {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/r/b-dir", "/r/.git"], files: ["/r/a.txt": 1, "/r/.env": 1])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/r")
	await model.loadChildren(of: model.root)
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == ["b-dir", "a.txt"])
	model.showsHiddenFiles = true
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == [".git", "b-dir", ".env", "a.txt"])
}

@MainActor @Test func sortingUsesFinderOrderForNumbers() async {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: ["/r/img10.jpg": 1, "/r/img2.jpg": 1, "/r/Img1.jpg": 1])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/r")
	await model.loadChildren(of: model.root)
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == ["Img1.jpg", "img2.jpg", "img10.jpg"])
}

@MainActor @Test func revealLoadsAncestors() async throws {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard/DCIM/Camera"])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/")
	let chain: [FileTreeNode] = try await model.reveal(path: "/sdcard/DCIM/Camera")
	#expect(chain.map(\.item.path) == ["/", "/sdcard", "/sdcard/DCIM", "/sdcard/DCIM/Camera"])
	#expect(chain[2].parent === chain[1])
	await #expect(throws: FileSystemError.notFound(path: "/sdcard/nope")) {
		_ = try await model.reveal(path: "/sdcard/nope")
	}
}

@MainActor @Test func permissionDeniedIsStoredOnNode() async throws {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/data"], errors: ["/data": .permissionDenied(path: "/data")])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/")
	await model.loadChildren(of: model.root)
	let data: FileTreeNode? = model.visibleChildren(of: model.root).first
	#expect(data?.item.path == "/data")
	await model.loadChildren(of: data!)
	#expect(data?.loadError == .permissionDenied(path: "/data"))
	#expect(data?.children?.isEmpty == true)
}

@MainActor @Test func refreshKeepsIdentityOfUnchangedNodes() async throws {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/r/keep/inner"], files: ["/r/old.txt": 1])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/r")
	await model.loadChildren(of: model.root)
	let keep: FileTreeNode? = model.visibleChildren(of: model.root).first
	await model.loadChildren(of: keep!)
	try await provider.delete(["/r/old.txt"])
	try await provider.createDirectory("/r/new")
	try await provider.createDirectory("/r/keep/added")
	await model.refresh(model.root)
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == ["keep", "new"])
	#expect(model.visibleChildren(of: model.root).first === keep)
	#expect(model.visibleChildren(of: keep!).map(\.item.name) == ["added", "inner"])
}

@MainActor @Test func setRootReplacesTree() async {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/a/x", "/b/y"])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/a")
	model.setRoot("/b")
	await model.loadChildren(of: model.root)
	#expect(model.root.item.path == "/b")
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == ["y"])
}

@MainActor @Test func nodeLookupByPath() async throws {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard/DCIM"])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/")
	_ = try await model.reveal(path: "/sdcard/DCIM")
	#expect(model.loadedNode(atPath: "/sdcard/DCIM")?.item.name == "DCIM")
	#expect(model.loadedNode(atPath: "/nope") == nil)
}

@MainActor @Test func visibleChildrenIsCheapWhenCalledOncePerRow() async {
	var files: [String: Int64] = [:]
	for index: Int in 0..<1_000 {
		files["/r/IMG_\(index).jpg"] = 1
	}
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: files)
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/r")
	await model.loadChildren(of: model.root)
	let clock: ContinuousClock = ContinuousClock()
	let elapsed: Duration = clock.measure {
		for index: Int in 0..<1_000 {
			_ = model.visibleChildren(of: model.root)[index]
		}
	}
	#expect(elapsed < .milliseconds(200))
}

@MainActor @Test func visibleChildrenFollowsHiddenToggleAndRefresh() async {
	let provider: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: ["/r/a.txt": 1, "/r/.env": 1])
	let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: "/r")
	await model.loadChildren(of: model.root)
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == ["a.txt"])
	model.showsHiddenFiles = true
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == [".env", "a.txt"])
	try? await provider.createDirectory("/r/b")
	await model.refresh(model.root)
	#expect(model.visibleChildren(of: model.root).map(\.item.name) == ["b", ".env", "a.txt"])
}
