import Testing
@testable import AdbCommanderCore

@Test func copiesFolderAndReportsProgress() async throws {
	let env: TransferTestEnvironment = .make(deviceFiles: ["/sdcard/DCIM/a.jpg": 10, "/sdcard/DCIM/b.jpg": 5], localDirectories: ["/Users/k/Desktop"])
	let progress: ProgressRecorder = ProgressRecorder()
	let report: TransferReport = await env.service.run(TransferRequest(kind: .copy, from: .device, sources: [.directory("/sdcard/DCIM")], targetDirectory: "/Users/k/Desktop"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: progress.record)
	#expect(report == TransferReport(completedFiles: 2, skippedPaths: [], failures: [], deletedSources: [], wasCancelled: false))
	#expect(try await env.local.itemInfo("/Users/k/Desktop/DCIM/a.jpg")?.size == 10)
	#expect(progress.last == TransferProgress(currentPath: "/sdcard/DCIM/b.jpg", filesDone: 2, totalFiles: 2, bytesDone: 15, totalBytes: 15))
}

@Test func moveDeletesSourceOnlyAfterVerifiedCopy() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/a.txt": 3], deviceDirectories: ["/sdcard/Download"])
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: [.file("/Users/k/a.txt", size: 3)], targetDirectory: "/sdcard/Download"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.deletedSources == ["/Users/k/a.txt"])
	#expect(try await env.local.itemInfo("/Users/k/a.txt") == nil)
	#expect(try await env.device.itemInfo("/sdcard/Download/a.txt")?.size == 3)
}

@Test func verificationMismatchKeepsSourceAndRemovesTarget() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/a.txt": 3], deviceDirectories: ["/sdcard/Download"], transferrerTruncatesTo: 1)
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: [.file("/Users/k/a.txt", size: 3)], targetDirectory: "/sdcard/Download"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.failures == [TransferFailure(path: "/Users/k/a.txt", error: .verificationFailed(path: "/sdcard/Download/a.txt"))])
	#expect(report.deletedSources.isEmpty)
	#expect(try await env.device.itemInfo("/sdcard/Download/a.txt") == nil)
	#expect(try await env.local.itemInfo("/Users/k/a.txt") != nil)
}

@Test func disconnectMidTransferStopsAndKeepsSource() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/d/1.bin": 4, "/Users/k/d/2.bin": 4, "/Users/k/d/3.bin": 4], deviceDirectories: ["/sdcard"], transferrerFailsAt: "/Users/k/d/2.bin", failure: .deviceDisconnected, writesPartialBeforeFailing: true)
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.completedFiles == 1)
	#expect(report.failures == [TransferFailure(path: "/Users/k/d/2.bin", error: .deviceDisconnected)])
	#expect(report.deletedSources.isEmpty)
	#expect(try await env.device.itemInfo("/sdcard/d/2.bin") == nil)
	#expect(try await env.device.itemInfo("/sdcard/d/3.bin") == nil)
	#expect(try await env.local.itemInfo("/Users/k/d/1.bin") != nil)
}

@Test func noSpaceFailureRemovesPartialFile() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/big.iso": 100], deviceDirectories: ["/sdcard"], transferrerFailsAt: "/Users/k/big.iso", failure: .noSpace(path: "/sdcard/big.iso"), writesPartialBeforeFailing: true)
	let report: TransferReport = await env.service.run(TransferRequest(kind: .copy, from: .local, sources: [.file("/Users/k/big.iso", size: 100)], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.failures == [TransferFailure(path: "/Users/k/big.iso", error: .noSpace(path: "/sdcard/big.iso"))])
	#expect(try await env.device.itemInfo("/sdcard/big.iso") == nil)
}

@Test func conflictSkipAllAndMergeIntoExistingFolder() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/d/a": 1, "/Users/k/d/b": 1, "/Users/k/d/c": 1], deviceFiles: ["/sdcard/d/a": 9, "/sdcard/d/b": 9])
	let report: TransferReport = await env.service.run(TransferRequest(kind: .copy, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .skipAll }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.skippedPaths == ["/Users/k/d/a", "/Users/k/d/b"])
	#expect(report.completedFiles == 1)
	#expect(try await env.device.itemInfo("/sdcard/d/a")?.size == 9)
	#expect(try await env.device.itemInfo("/sdcard/d/c")?.size == 1)
}

@Test func conflictReplaceOverwritesAndMoveDeletesSource() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/a": 2], deviceFiles: ["/sdcard/a": 9])
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: [.file("/Users/k/a", size: 2)], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .replace }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.completedFiles == 1)
	#expect(try await env.device.itemInfo("/sdcard/a")?.size == 2)
	#expect(report.deletedSources == ["/Users/k/a"])
}

@Test func moveWithSkippedFileKeepsSourceFolder() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/d/a": 1, "/Users/k/d/b": 1], deviceFiles: ["/sdcard/d/a": 9])
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .skip }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.deletedSources.isEmpty)
	#expect(try await env.local.itemInfo("/Users/k/d/b") != nil)
}

@Test func cancelStopsAndReportsCancelled() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/d/1": 1, "/Users/k/d/2": 1], deviceDirectories: ["/sdcard"], transferrerFailsAt: "/Users/k/d/1", thrownError: CancellationError())
	let report: TransferReport = await env.service.run(TransferRequest(kind: .copy, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.wasCancelled)
	#expect(report.completedFiles == 0)
	#expect(try await env.device.itemInfo("/sdcard/d/2") == nil)
}

@Test func conflictCancelStopsRun() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/a": 1, "/Users/k/b": 1], deviceFiles: ["/sdcard/a": 9])
	let report: TransferReport = await env.service.run(TransferRequest(kind: .copy, from: .local, sources: [.file("/Users/k/a", size: 1), .file("/Users/k/b", size: 1)], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.wasCancelled)
	#expect(try await env.device.itemInfo("/sdcard/b") == nil)
}

@Test func copyListsEachTargetDirectoryOnceInsteadOfQueryingEveryFile() async throws {
	let local: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: ["/Users/k/d/a": 1, "/Users/k/d/b": 1, "/Users/k/d/sub/c": 1])
	let device: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard"])
	let counting: CountingFileSystemProvider = CountingFileSystemProvider(wrapping: device)
	let service: TransferService = TransferService(localProvider: local, deviceProvider: counting, transferrer: FakeFileTransferrer(local: local, device: device))
	let report: TransferReport = await service.run(TransferRequest(kind: .copy, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.completedFiles == 3)
	#expect(counting.itemInfoCalls == 0)
	#expect(counting.listDirectoryCalls == 1)
	#expect(try await device.itemInfo("/sdcard/d/sub/c")?.size == 1)
}

@Test func moveVerifiesEveryCopiedFile() async throws {
	let local: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: ["/Users/k/d/a": 1, "/Users/k/d/b": 1])
	let device: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard"])
	let counting: CountingFileSystemProvider = CountingFileSystemProvider(wrapping: device)
	let service: TransferService = TransferService(localProvider: local, deviceProvider: counting, transferrer: FakeFileTransferrer(local: local, device: device))
	let report: TransferReport = await service.run(TransferRequest(kind: .move, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.deletedSources == ["/Users/k/d"])
	#expect(counting.itemInfoCalls == 2)
}

@Test func conflictDetectionIgnoresLetterCase() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/A.JPG": 2], deviceFiles: ["/sdcard/a.jpg": 9])
	let counter: AskCounter = AskCounter(answer: .skip)
	let report: TransferReport = await env.service.run(TransferRequest(kind: .copy, from: .local, sources: [.file("/Users/k/A.JPG", size: 2)], targetDirectory: "/sdcard"), askConflict: counter.ask, onProgress: { (_: TransferProgress) -> Void in })
	#expect(await counter.count == 1)
	#expect(report.completedFiles == 0)
	#expect(try await env.device.itemInfo("/sdcard/a.jpg")?.size == 9)
}

@Test func moveNeverReplacesAFileWrittenEarlierInTheSameRun() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/A/x.jpg": 2, "/Users/k/B/x.jpg": 5], deviceDirectories: ["/sdcard"])
	let sources: [FileItem] = [.file("/Users/k/A/x.jpg", size: 2), .file("/Users/k/B/x.jpg", size: 5)]
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: sources, targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .replaceAll }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.deletedSources == ["/Users/k/A/x.jpg"])
	#expect(report.failures == [TransferFailure(path: "/Users/k/B/x.jpg", error: .alreadyExists(path: "/sdcard/x.jpg"))])
	#expect(try await env.local.itemInfo("/Users/k/B/x.jpg")?.size == 5)
	#expect(try await env.device.itemInfo("/sdcard/x.jpg")?.size == 2)
}

private struct CancellationHonoringProvider: FileSystemProvider {
	let wrapped: InMemoryFileSystemProvider

	func listDirectory(_ path: String) async throws -> [FileItem] {
		try Task.checkCancellation()
		return try await wrapped.listDirectory(path)
	}

	func itemInfo(_ path: String) async throws -> FileItem? {
		try Task.checkCancellation()
		return try await wrapped.itemInfo(path)
	}

	func createDirectory(_ path: String) async throws {
		try Task.checkCancellation()
		try await wrapped.createDirectory(path)
	}

	func delete(_ paths: [String]) async throws {
		try Task.checkCancellation()
		try await wrapped.delete(paths)
	}

	func rename(_ path: String, to newName: String) async throws {
		try Task.checkCancellation()
		try await wrapped.rename(path, to: newName)
	}
}

private struct CancelMidPushTransferrer: FileTransferring {
	let device: InMemoryFileSystemProvider

	func push(localPath: String, remotePath: String) async throws {
		try device.writeFile(remotePath, size: 1)
		withUnsafeCurrentTask { (task: UnsafeCurrentTask?) -> Void in
			task?.cancel()
		}
		throw CancellationError()
	}

	func pull(remotePath: String, localPath: String) async throws {
		throw CancellationError()
	}
}

@Test func cancelledPushRemovesPartialFileEvenThoughTaskIsCancelled() async throws {
	let local: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: ["/Users/k/big.bin": 100])
	let device: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/sdcard"])
	let service: TransferService = TransferService(localProvider: local, deviceProvider: CancellationHonoringProvider(wrapped: device), transferrer: CancelMidPushTransferrer(device: device))
	let report: TransferReport = await Task {
		await service.run(TransferRequest(kind: .copy, from: .local, sources: [.file("/Users/k/big.bin", size: 100)], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	}.value
	#expect(report.wasCancelled)
	#expect(try await device.itemInfo("/sdcard/big.bin") == nil)
}

@Test func adbServerConflictStopsTheRun() async throws {
	let env: TransferTestEnvironment = .make(localFiles: ["/Users/k/d/a": 1, "/Users/k/d/b": 1], deviceDirectories: ["/sdcard"], transferrerFailsAt: "/Users/k/d/a", failure: .adbServerConflict(serverProtocolVersion: 40))
	let report: TransferReport = await env.service.run(TransferRequest(kind: .move, from: .local, sources: [.directory("/Users/k/d")], targetDirectory: "/sdcard"), askConflict: { (_: Conflict) -> ConflictChoice in .cancel }, onProgress: { (_: TransferProgress) -> Void in })
	#expect(report.failures.count == 1)
	#expect(report.completedFiles == 0)
	#expect(try await env.device.itemInfo("/sdcard/d/b") == nil)
	#expect(report.deletedSources.isEmpty)
}
