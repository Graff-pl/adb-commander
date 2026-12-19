import Testing
@testable import AdbCommanderCore

@Test func normalizerDropsChildrenOfSelectedFolders() {
	let dir: FileItem = .directory("/sdcard/DCIM")
	let child: FileItem = .file("/sdcard/DCIM/a.jpg", size: 1)
	let other: FileItem = .file("/sdcard/DCIMX/b.jpg", size: 1)
	#expect(SelectionNormalizer.normalize([child, dir, other]) == [dir, other])
}

@Test func targetResolution() {
	#expect(TargetResolver.targetDirectory(selected: .file("/sdcard/Download/a.pdf", size: 1), side: .device, panelRootPath: "/") == "/sdcard/Download")
	#expect(TargetResolver.targetDirectory(selected: .directory("/Users/k/Photos"), side: .local, panelRootPath: "/Users/k") == "/Users/k/Photos")
	#expect(TargetResolver.targetDirectory(selected: nil, side: .device, panelRootPath: "/") == "/sdcard")
	#expect(TargetResolver.targetDirectory(selected: nil, side: .local, panelRootPath: "/Users/k") == "/Users/k")
}

@Test func plannerWalksFoldersAndSkipsNestedSymlinks() async throws {
	let source: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard/DCIM", "/sdcard/DCIM/Camera"], files: ["/sdcard/DCIM/Camera/a.jpg": 10, "/sdcard/DCIM/b.jpg": 5], symlinks: ["/sdcard/DCIM/link": "/sdcard"])
	let request: TransferRequest = TransferRequest(kind: .copy, from: .device, sources: [.directory("/sdcard/DCIM")], targetDirectory: "/Users/k/Desktop")
	let plan: TransferPlan = try await TransferPlanner(source: source).plan(request)
	#expect(plan.totalFiles == 2)
	#expect(plan.totalBytes == 15)
	#expect(plan.steps.first == TransferStep(action: .makeDirectory, sourcePath: "/sdcard/DCIM", targetPath: "/Users/k/Desktop/DCIM", topLevelIndex: 0))
	#expect(plan.steps.contains(TransferStep(action: .copyFile(size: 10), sourcePath: "/sdcard/DCIM/Camera/a.jpg", targetPath: "/Users/k/Desktop/DCIM/Camera/a.jpg", topLevelIndex: 0)))
	#expect(plan.steps.contains { (step: TransferStep) -> Bool in step.action == .skipSymlink && step.sourcePath == "/sdcard/DCIM/link" })
	let cameraIndex: Int? = plan.steps.firstIndex { (step: TransferStep) -> Bool in step.sourcePath == "/sdcard/DCIM/Camera" }
	let fileIndex: Int? = plan.steps.firstIndex { (step: TransferStep) -> Bool in step.sourcePath == "/sdcard/DCIM/Camera/a.jpg" }
	#expect(cameraIndex != nil && fileIndex != nil && cameraIndex! < fileIndex!)
}

@Test func plannerTreatsTopLevelSymlinkToDirectoryAsDirectory() async throws {
	let source: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: ["/storage/emulated/0/a.txt": 3], symlinks: ["/sdcard": "/storage/emulated/0"])
	let link: FileItem = FileItem(path: "/sdcard", name: "sdcard", kind: .symlink(targetIsDirectory: true), size: 0, modified: .now, permissions: nil)
	let plan: TransferPlan = try await TransferPlanner(source: source).plan(TransferRequest(kind: .copy, from: .device, sources: [link, .file("/x/b.bin", size: 7)], targetDirectory: "/Users/k"))
	#expect(plan.steps == [
		TransferStep(action: .makeDirectory, sourcePath: "/sdcard", targetPath: "/Users/k/sdcard", topLevelIndex: 0),
		TransferStep(action: .copyFile(size: 3), sourcePath: "/sdcard/a.txt", targetPath: "/Users/k/sdcard/a.txt", topLevelIndex: 0),
		TransferStep(action: .copyFile(size: 7), sourcePath: "/x/b.bin", targetPath: "/Users/k/b.bin", topLevelIndex: 1),
	])
}
