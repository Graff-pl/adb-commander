import Foundation

public struct TransferService: Sendable {
	private let localProvider: any FileSystemProvider
	private let deviceProvider: any FileSystemProvider
	private let transferrer: any FileTransferring

	public init(localProvider: any FileSystemProvider, deviceProvider: any FileSystemProvider, transferrer: any FileTransferring) {
		self.localProvider = localProvider
		self.deviceProvider = deviceProvider
		self.transferrer = transferrer
	}

	public func run(_ request: TransferRequest, askConflict: @escaping @Sendable (Conflict) async -> ConflictChoice, onProgress: @escaping @Sendable (TransferProgress) -> Void) async -> TransferReport {
		let source: any FileSystemProvider = provider(for: request.from)
		let target: any FileSystemProvider = provider(for: request.from.opposite)
		let plan: TransferPlan
		do {
			plan = try await TransferPlanner(source: source).plan(request)
		} catch is CancellationError {
			return TransferReport(completedFiles: 0, skippedPaths: [], failures: [], deletedSources: [], wasCancelled: true)
		} catch {
			let path: String = request.sources.first?.path ?? request.targetDirectory
			return TransferReport(completedFiles: 0, skippedPaths: [], failures: [TransferFailure(path: path, error: TransferService.map(error))], deletedSources: [], wasCancelled: false)
		}
		var state: RunState = RunState()
		var resolver: ConflictResolver = ConflictResolver()
		var stepIndex: Int = 0
		while stepIndex < plan.steps.count {
			let step: TransferStep = plan.steps[stepIndex]
			stepIndex += 1
			if Task.isCancelled {
				state.wasCancelled = true
				stepIndex -= 1
				break
			}
			if state.skippedSubtrees.contains(where: { (base: String) -> Bool in RemotePath.isInside(step.targetPath, base: base) }) {
				state.incompleteItems.insert(step.topLevelIndex)
				continue
			}
			let outcome: StepOutcome
			switch step.action {
			case .skipSymlink:
				state.skippedPaths.append(step.sourcePath)
				state.incompleteItems.insert(step.topLevelIndex)
				outcome = .continueRun
			case .makeDirectory:
				outcome = await makeDirectory(step, target: target, resolver: &resolver, askConflict: askConflict, state: &state)
			case .copyFile(let size):
				outcome = await copyFile(step, size: size, from: request.from, verifiesCopies: request.kind == .move, target: target, resolver: &resolver, askConflict: askConflict, state: &state)
				if state.completedPaths.contains(step.sourcePath) {
					onProgress(TransferProgress(currentPath: step.sourcePath, filesDone: state.completedFiles, totalFiles: plan.totalFiles, bytesDone: state.bytesDone, totalBytes: plan.totalBytes))
				}
			}
			if outcome == .stopRun {
				break
			}
		}
		for remaining: TransferStep in plan.steps[min(stepIndex, plan.steps.count)...] {
			state.incompleteItems.insert(remaining.topLevelIndex)
		}
		var deletedSources: [String] = []
		if request.kind == .move && !state.wasCancelled {
			for (index, item): (Int, FileItem) in request.sources.enumerated() where !state.incompleteItems.contains(index) {
				do {
					try await source.delete([item.path])
					deletedSources.append(item.path)
				} catch {
					state.failures.append(TransferFailure(path: item.path, error: TransferService.map(error)))
				}
			}
		}
		return TransferReport(completedFiles: state.completedFiles, skippedPaths: state.skippedPaths, failures: state.failures, deletedSources: deletedSources, wasCancelled: state.wasCancelled)
	}

	private func makeDirectory(_ step: TransferStep, target: any FileSystemProvider, resolver: inout ConflictResolver, askConflict: @escaping @Sendable (Conflict) async -> ConflictChoice, state: inout RunState) async -> StepOutcome {
		do {
			guard let existing: FileItem = try await existingItem(at: step.targetPath, target: target, state: &state) else {
				try await createDirectory(step.targetPath, target: target, state: &state)
				return .continueRun
			}
			if existing.isDirectoryLike {
				return .continueRun
			}
			if state.wasWritten(existing.path) {
				throw FileSystemError.alreadyExists(path: existing.path)
			}
			switch await resolver.resolve(Conflict(sourcePath: step.sourcePath, existing: existing), ask: askConflict) {
			case .replace:
				try await target.delete([existing.path])
				state.forget(existing.path)
				try await createDirectory(step.targetPath, target: target, state: &state)
				return .continueRun
			case .skip:
				state.skippedPaths.append(step.sourcePath)
				state.incompleteItems.insert(step.topLevelIndex)
				state.skippedSubtrees.append(step.targetPath)
				return .continueRun
			case .cancel:
				state.wasCancelled = true
				return .stopRun
			}
		} catch is CancellationError {
			state.wasCancelled = true
			return .stopRun
		} catch {
			let mapped: FileSystemError = TransferService.map(error)
			state.failures.append(TransferFailure(path: step.sourcePath, error: mapped))
			state.incompleteItems.insert(step.topLevelIndex)
			state.skippedSubtrees.append(step.targetPath)
			return TransferService.stopsRun(mapped) ? .stopRun : .continueRun
		}
	}

	private func copyFile(_ step: TransferStep, size: Int64, from side: PanelSide, verifiesCopies: Bool, target: any FileSystemProvider, resolver: inout ConflictResolver, askConflict: @escaping @Sendable (Conflict) async -> ConflictChoice, state: inout RunState) async -> StepOutcome {
		do {
			if let existing: FileItem = try await existingItem(at: step.targetPath, target: target, state: &state) {
				if state.wasWritten(existing.path) {
					throw FileSystemError.alreadyExists(path: existing.path)
				}
				switch await resolver.resolve(Conflict(sourcePath: step.sourcePath, existing: existing), ask: askConflict) {
				case .replace:
					try await target.delete([existing.path])
					state.forget(existing.path)
				case .skip:
					state.skippedPaths.append(step.sourcePath)
					state.incompleteItems.insert(step.topLevelIndex)
					return .continueRun
				case .cancel:
					state.wasCancelled = true
					return .stopRun
				}
			}
		} catch is CancellationError {
			state.wasCancelled = true
			return .stopRun
		} catch {
			let mapped: FileSystemError = TransferService.map(error)
			state.failures.append(TransferFailure(path: step.sourcePath, error: mapped))
			state.incompleteItems.insert(step.topLevelIndex)
			return TransferService.stopsRun(mapped) ? .stopRun : .continueRun
		}
		do {
			switch side {
			case .local:
				try await transferrer.push(localPath: step.sourcePath, remotePath: step.targetPath)
			case .device:
				try await transferrer.pull(remotePath: step.sourcePath, localPath: step.targetPath)
			}
			if verifiesCopies {
				let copied: FileItem? = try await target.itemInfo(step.targetPath)
				guard copied?.size == size else {
					throw FileSystemError.verificationFailed(path: step.targetPath)
				}
			}
			state.remember(FileItem(path: step.targetPath, name: RemotePath.lastComponent(step.targetPath), kind: .file, size: size, modified: .now, permissions: nil))
			state.markWritten(step.targetPath)
			state.completedFiles += 1
			state.bytesDone += size
			state.completedPaths.insert(step.sourcePath)
			return .continueRun
		} catch is CancellationError {
			await TransferService.removePartial(step.targetPath, target: target)
			state.forget(step.targetPath)
			state.wasCancelled = true
			state.incompleteItems.insert(step.topLevelIndex)
			return .stopRun
		} catch {
			await TransferService.removePartial(step.targetPath, target: target)
			state.forget(step.targetPath)
			let mapped: FileSystemError = TransferService.map(error)
			state.failures.append(TransferFailure(path: step.sourcePath, error: mapped))
			state.incompleteItems.insert(step.topLevelIndex)
			return TransferService.stopsRun(mapped) ? .stopRun : .continueRun
		}
	}

	private func existingItem(at path: String, target: any FileSystemProvider, state: inout RunState) async throws -> FileItem? {
		let parent: String = RemotePath.parent(path)
		if state.targetListings[parent] == nil {
			let items: [FileItem] = try await target.listDirectory(parent)
			state.targetListings[parent] = Dictionary(items.map { (item: FileItem) -> (String, FileItem) in (RunState.foldedName(item.name), item) }, uniquingKeysWith: { (first: FileItem, _: FileItem) -> FileItem in first })
		}
		return state.targetListings[parent]?[RunState.foldedName(RemotePath.lastComponent(path))]
	}

	private func createDirectory(_ path: String, target: any FileSystemProvider, state: inout RunState) async throws {
		try await target.createDirectory(path)
		state.remember(FileItem(path: path, name: RemotePath.lastComponent(path), kind: .directory, size: 0, modified: .now, permissions: nil))
		state.targetListings[path] = [:]
	}

	private func provider(for side: PanelSide) -> any FileSystemProvider {
		switch side {
		case .local:
			return localProvider
		case .device:
			return deviceProvider
		}
	}

	private static func removePartial(_ path: String, target: any FileSystemProvider) async {
		let cleanup: Task<Void, Never> = Task.detached {
			try? await target.delete([path])
		}
		await cleanup.value
	}

	private static func map(_ error: Error) -> FileSystemError {
		if let fileSystemError: FileSystemError = error as? FileSystemError {
			return fileSystemError
		}
		return .commandFailed(message: String(describing: error))
	}

	private static func stopsRun(_ error: FileSystemError) -> Bool {
		switch error {
		case .deviceDisconnected, .deviceUnauthorized, .adbServerConflict:
			return true
		default:
			return false
		}
	}
}

private enum StepOutcome: Equatable {
	case continueRun
	case stopRun
}

private struct RunState {
	var completedFiles: Int = 0
	var bytesDone: Int64 = 0
	var completedPaths: Set<String> = []
	var skippedPaths: [String] = []
	var failures: [TransferFailure] = []
	var incompleteItems: Set<Int> = []
	var skippedSubtrees: [String] = []
	var wasCancelled: Bool = false
	var targetListings: [String: [String: FileItem]] = [:]
	var writtenPaths: Set<String> = []

	static func foldedName(_ name: String) -> String {
		return name.folding(options: [.caseInsensitive], locale: nil)
	}

	mutating func markWritten(_ path: String) {
		writtenPaths.insert(RunState.foldedName(path))
	}

	func wasWritten(_ path: String) -> Bool {
		return writtenPaths.contains(RunState.foldedName(path))
	}

	mutating func remember(_ item: FileItem) {
		let parent: String = RemotePath.parent(item.path)
		if targetListings[parent] != nil {
			targetListings[parent]?[RunState.foldedName(item.name)] = item
		}
	}

	mutating func forget(_ path: String) {
		targetListings[RemotePath.parent(path)]?[RunState.foldedName(RemotePath.lastComponent(path))] = nil
		for key: String in targetListings.keys where RemotePath.isInside(key, base: path) {
			targetListings[key] = nil
		}
	}
}
