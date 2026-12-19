public struct TransferPlanner: Sendable {
	private let source: any FileSystemProvider

	public init(source: any FileSystemProvider) {
		self.source = source
	}

	public func plan(_ request: TransferRequest) async throws -> TransferPlan {
		var steps: [TransferStep] = []
		for (index, item): (Int, FileItem) in request.sources.enumerated() {
			let target: String = RemotePath.join(request.targetDirectory, item.name)
			try await appendSteps(for: item, target: target, index: index, isTopLevel: true, into: &steps)
		}
		var totalFiles: Int = 0
		var totalBytes: Int64 = 0
		for step: TransferStep in steps {
			if case .copyFile(let size) = step.action {
				totalFiles += 1
				totalBytes += size
			}
		}
		return TransferPlan(steps: steps, totalFiles: totalFiles, totalBytes: totalBytes)
	}

	private func appendSteps(for item: FileItem, target: String, index: Int, isTopLevel: Bool, into steps: inout [TransferStep]) async throws {
		let followsDirectory: Bool = item.kind == .directory || (isTopLevel && item.kind == .symlink(targetIsDirectory: true))
		if followsDirectory {
			steps.append(TransferStep(action: .makeDirectory, sourcePath: item.path, targetPath: target, topLevelIndex: index))
			let children: [FileItem] = try await source.listDirectory(item.path).sorted { (left: FileItem, right: FileItem) -> Bool in left.name < right.name }
			for child: FileItem in children {
				try await appendSteps(for: child, target: RemotePath.join(target, child.name), index: index, isTopLevel: false, into: &steps)
			}
			return
		}
		if item.kind == .file {
			steps.append(TransferStep(action: .copyFile(size: item.size), sourcePath: item.path, targetPath: target, topLevelIndex: index))
			return
		}
		steps.append(TransferStep(action: .skipSymlink, sourcePath: item.path, targetPath: target, topLevelIndex: index))
	}
}
