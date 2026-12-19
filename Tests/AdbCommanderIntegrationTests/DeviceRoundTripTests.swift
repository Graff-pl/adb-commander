import Foundation
import Testing
@testable import AdbCommanderCore

@Suite(.serialized, .enabled(if: IntegrationEnvironment.isDeviceAvailable))
struct DeviceRoundTripTests {
	private let noConflicts: @Sendable (Conflict) async -> ConflictChoice = { (_: Conflict) -> ConflictChoice in .cancel }
	private let noProgress: @Sendable (TransferProgress) -> Void = { (_: TransferProgress) -> Void in }

	@Test func listsSdcard() async throws {
		let items: [FileItem] = try await IntegrationEnvironment.device.listDirectory("/sdcard")
		#expect(items.contains { (item: FileItem) -> Bool in item.name == "DCIM" && item.isDirectoryLike })
	}

	@Test func sandboxBlocksRealDeviceWriteOutsideTestFolder() async throws {
		await #expect(throws: FileSystemError.outsideSandbox(path: "/sdcard/adb-commander-should-not-exist")) {
			try await IntegrationEnvironment.device.createDirectory("/sdcard/adb-commander-should-not-exist")
		}
		#expect(try await AdbFileSystemProvider(client: IntegrationEnvironment.client, serial: IntegrationEnvironment.serial ?? "").itemInfo("/sdcard/adb-commander-should-not-exist") == nil)
	}

	@Test func roundTripsHostileNames() async throws {
		let names: [String] = ["a b.txt", "it's.txt", "$HOME.txt", "zażółć gęślą jaźń.txt", "🎉.txt", "-dash.txt"]
		let run: IntegrationRun = try await IntegrationRun.start()
		let localDir: String = try run.makeLocalFiles(names, size: 1024)
		let folder: FileItem = FileItem(path: localDir, name: RemotePath.lastComponent(localDir), kind: .directory, size: 0, modified: .now, permissions: nil)
		let report: TransferReport = await run.service.run(TransferRequest(kind: .copy, from: .local, sources: [folder], targetDirectory: run.remoteDir), askConflict: noConflicts, onProgress: noProgress)
		#expect(report.failures.isEmpty)
		let listed: [FileItem] = try await run.device.listDirectory(RemotePath.join(run.remoteDir, folder.name))
		#expect(Set(listed.map(\.name)) == Set(names))
		let back: String = try run.makeLocalEmptyDirectory()
		let pullReport: TransferReport = await run.service.run(TransferRequest(kind: .copy, from: .device, sources: listed, targetDirectory: back), askConflict: noConflicts, onProgress: noProgress)
		#expect(pullReport.failures.isEmpty)
		#expect(Set(try FileManager.default.contentsOfDirectory(atPath: back)) == Set(names))
		try await run.finish()
	}

	@Test func nameWithNewlineIsRejectedByDeviceAndReported() async throws {
		let run: IntegrationRun = try await IntegrationRun.start()
		let localDir: String = try run.makeLocalFiles(["line\nbreak.txt", "ok.txt"], size: 10)
		let folder: FileItem = FileItem(path: localDir, name: RemotePath.lastComponent(localDir), kind: .directory, size: 0, modified: .now, permissions: nil)
		let report: TransferReport = await run.service.run(TransferRequest(kind: .move, from: .local, sources: [folder], targetDirectory: run.remoteDir), askConflict: noConflicts, onProgress: noProgress)
		let remoteFile: String = RemotePath.join(RemotePath.join(run.remoteDir, folder.name), "line\nbreak.txt")
		#expect(report.failures == [TransferFailure(path: RemotePath.join(localDir, "line\nbreak.txt"), error: .permissionDenied(path: remoteFile))])
		#expect(report.completedFiles == 1)
		#expect(report.deletedSources.isEmpty)
		#expect(FileManager.default.fileExists(atPath: RemotePath.join(localDir, "line\nbreak.txt")))
		try await run.finish()
	}

	@Test func mkdirRenameDeleteOnDevice() async throws {
		let run: IntegrationRun = try await IntegrationRun.start()
		let original: String = RemotePath.join(run.remoteDir, "x y")
		let renamed: String = RemotePath.join(run.remoteDir, "zażółć")
		try await run.device.createDirectory(original)
		try await run.device.rename(original, to: "zażółć")
		#expect(try await run.device.itemInfo(original) == nil)
		#expect(try await run.device.itemInfo(renamed)?.kind == .directory)
		try await run.device.delete([renamed])
		#expect(try await run.device.itemInfo(renamed) == nil)
		try await run.finish()
	}

	@Test func thousandSmallFiles() async throws {
		let run: IntegrationRun = try await IntegrationRun.start()
		let names: [String] = (0..<1000).map { (index: Int) -> String in "file-\(index).bin" }
		let localDir: String = try run.makeLocalFiles(names, size: 100)
		let folder: FileItem = FileItem(path: localDir, name: RemotePath.lastComponent(localDir), kind: .directory, size: 0, modified: .now, permissions: nil)
		let report: TransferReport = await run.service.run(TransferRequest(kind: .copy, from: .local, sources: [folder], targetDirectory: run.remoteDir), askConflict: noConflicts, onProgress: noProgress)
		#expect(report.completedFiles == 1000)
		let remoteFolder: String = RemotePath.join(run.remoteDir, folder.name)
		#expect(try await run.device.listDirectory(remoteFolder).count == 1000)
		let back: String = try run.makeLocalEmptyDirectory()
		let remoteItem: FileItem? = try await run.device.itemInfo(remoteFolder)
		let moveReport: TransferReport = await run.service.run(TransferRequest(kind: .move, from: .device, sources: [try #require(remoteItem)], targetDirectory: back), askConflict: noConflicts, onProgress: noProgress)
		#expect(moveReport.deletedSources == [remoteFolder])
		#expect(try FileManager.default.contentsOfDirectory(atPath: RemotePath.join(back, folder.name)).count == 1000)
		try await run.finish()
	}

	@Test(.enabled(if: IntegrationEnvironment.isLargeTestEnabled)) func fileLargerThanTwoGigabytes() async throws {
		let freeKilobytes: Int64 = try await IntegrationEnvironment.freeKilobytesOnSdcard()
		try #require(freeKilobytes >= 2_600_000)
		let run: IntegrationRun = try await IntegrationRun.start()
		let size: UInt64 = 2_200_000_000
		let localPath: String = RemotePath.join(run.localRoot, "large.bin")
		FileManager.default.createFile(atPath: localPath, contents: nil)
		let handle: FileHandle = try FileHandle(forWritingTo: URL(filePath: localPath))
		try handle.truncate(atOffset: size)
		try handle.close()
		let item: FileItem = FileItem(path: localPath, name: "large.bin", kind: .file, size: Int64(size), modified: .now, permissions: nil)
		let report: TransferReport = await run.service.run(TransferRequest(kind: .copy, from: .local, sources: [item], targetDirectory: run.remoteDir), askConflict: noConflicts, onProgress: noProgress)
		#expect(report.failures.isEmpty)
		let remote: FileItem? = try await run.device.itemInfo(RemotePath.join(run.remoteDir, "large.bin"))
		#expect(remote?.size == Int64(size))
		let back: String = try run.makeLocalEmptyDirectory()
		let pullReport: TransferReport = await run.service.run(TransferRequest(kind: .copy, from: .device, sources: [try #require(remote)], targetDirectory: back), askConflict: noConflicts, onProgress: noProgress)
		#expect(pullReport.failures.isEmpty)
		let attributes: [FileAttributeKey: Any] = try FileManager.default.attributesOfItem(atPath: RemotePath.join(back, "large.bin"))
		#expect((attributes[.size] as? NSNumber)?.uint64Value == size)
		try await run.finish()
	}
}
