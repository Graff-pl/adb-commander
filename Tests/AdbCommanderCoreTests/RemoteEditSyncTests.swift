import Foundation
import Testing
@testable import AdbCommanderCore

private struct RemoteEditEnvironment {
	static let remotePath: String = "/sdcard/notes.txt"
	static let localPath: String = "/cache/S/sdcard/notes.txt"

	let local: InMemoryFileSystemProvider
	let device: InMemoryFileSystemProvider
	let sync: RemoteEditSync

	static func make(remoteSize: Int64 = 10, transferrer: ((InMemoryFileSystemProvider, InMemoryFileSystemProvider) -> any FileTransferring)? = nil) -> RemoteEditEnvironment {
		let local: InMemoryFileSystemProvider = InMemoryFileSystemProvider(directories: ["/cache/S/sdcard"])
		let device: InMemoryFileSystemProvider = InMemoryFileSystemProvider(files: [remotePath: remoteSize])
		let resolved: any FileTransferring = transferrer?(local, device) ?? FakeFileTransferrer(local: local, device: device)
		let sync: RemoteEditSync = RemoteEditSync(remotePath: remotePath, localPath: localPath, localProvider: local, deviceProvider: device, transferrer: resolved)
		return RemoteEditEnvironment(local: local, device: device, sync: sync)
	}
}

private struct PushTruncatingTransferrer: FileTransferring {
	let local: InMemoryFileSystemProvider
	let device: InMemoryFileSystemProvider

	func push(localPath: String, remotePath: String) async throws {
		try device.writeFile(remotePath, size: 1)
	}

	func pull(remotePath: String, localPath: String) async throws {
		try await FakeFileTransferrer(local: local, device: device).pull(remotePath: remotePath, localPath: localPath)
	}
}

private let neverAsked: @Sendable (RemoteEditConflict) async -> RemoteEditConflictChoice = { (_: RemoteEditConflict) -> RemoteEditConflictChoice in
	Issue.record("conflict should not be asked")
	return .keepRemote
}

private actor ConflictRecorder {
	private let answer: RemoteEditConflictChoice
	private(set) var conflicts: [RemoteEditConflict] = []

	init(answer: RemoteEditConflictChoice) {
		self.answer = answer
	}

	nonisolated var ask: @Sendable (RemoteEditConflict) async -> RemoteEditConflictChoice {
		return { (conflict: RemoteEditConflict) -> RemoteEditConflictChoice in
			await self.record(conflict)
		}
	}

	private func record(_ conflict: RemoteEditConflict) -> RemoteEditConflictChoice {
		conflicts.append(conflict)
		return answer
	}
}

@Test func downloadPullsFileIntoCache() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	#expect(try await env.local.itemInfo(RemoteEditEnvironment.localPath)?.size == 10)
}

@Test func downloadOfMissingRemoteFileFails() async throws {
	let env: RemoteEditEnvironment = .make()
	try await env.device.delete([RemoteEditEnvironment.remotePath])
	await #expect(throws: FileSystemError.notFound(path: RemoteEditEnvironment.remotePath)) {
		try await env.sync.download()
	}
}

@Test func unchangedLocalCopyIsNotUploaded() async throws {
	let env: RemoteEditEnvironment = .make()
	try await env.sync.download()
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .unchanged)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .unchanged)
}

@Test func localChangeIsUploadedOnceItStopsChanging() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .pending)
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 25)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .pending)
	#expect(try await env.device.itemInfo(RemoteEditEnvironment.remotePath)?.size == 10)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .uploaded)
	#expect(try await env.device.itemInfo(RemoteEditEnvironment.remotePath)?.size == 25)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .unchanged)
}

@Test func secondSaveIsUploadedAgainWithoutConflict() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	_ = try await env.sync.syncIfChanged(askConflict: neverAsked)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .uploaded)
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 30)
	_ = try await env.sync.syncIfChanged(askConflict: neverAsked)
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .uploaded)
	#expect(try await env.device.itemInfo(RemoteEditEnvironment.remotePath)?.size == 30)
}

@Test func remoteChangeAsksAndUploadOverwrites() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	try env.device.writeFile(RemoteEditEnvironment.remotePath, size: 99)
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	let recorder: ConflictRecorder = ConflictRecorder(answer: .upload)
	_ = try await env.sync.syncIfChanged(askConflict: recorder.ask)
	#expect(try await env.sync.syncIfChanged(askConflict: recorder.ask) == .uploaded)
	#expect(await recorder.conflicts == [.remoteModified])
	#expect(try await env.device.itemInfo(RemoteEditEnvironment.remotePath)?.size == 20)
}

@Test func keepingRemoteLeavesPhoneFileAndDoesNotAskUntilNextSave() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	try env.device.writeFile(RemoteEditEnvironment.remotePath, size: 99)
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	let recorder: ConflictRecorder = ConflictRecorder(answer: .keepRemote)
	_ = try await env.sync.syncIfChanged(askConflict: recorder.ask)
	#expect(try await env.sync.syncIfChanged(askConflict: recorder.ask) == .keptRemote)
	#expect(try await env.sync.syncIfChanged(askConflict: recorder.ask) == .unchanged)
	#expect(await recorder.conflicts == [.remoteModified])
	#expect(try await env.device.itemInfo(RemoteEditEnvironment.remotePath)?.size == 99)
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 21)
	_ = try await env.sync.syncIfChanged(askConflict: recorder.ask)
	#expect(try await env.sync.syncIfChanged(askConflict: recorder.ask) == .keptRemote)
	#expect(await recorder.conflicts == [.remoteModified, .remoteModified])
}

@Test func deletedRemoteFileAsksBeforeRecreating() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	try await env.device.delete([RemoteEditEnvironment.remotePath])
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	let recorder: ConflictRecorder = ConflictRecorder(answer: .upload)
	_ = try await env.sync.syncIfChanged(askConflict: recorder.ask)
	#expect(try await env.sync.syncIfChanged(askConflict: recorder.ask) == .uploaded)
	#expect(await recorder.conflicts == [.remoteDeleted])
	#expect(try await env.device.itemInfo(RemoteEditEnvironment.remotePath)?.size == 20)
}

@Test func failedUploadThrowsAndIsNotRetriedUntilNextSave() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10) { (local: InMemoryFileSystemProvider, device: InMemoryFileSystemProvider) -> any FileTransferring in
		FakeFileTransferrer(local: local, device: device, failsAt: RemoteEditEnvironment.localPath, failure: FileSystemError.deviceDisconnected)
	}
	try await env.sync.download()
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	_ = try await env.sync.syncIfChanged(askConflict: neverAsked)
	await #expect(throws: FileSystemError.deviceDisconnected) {
		try await env.sync.syncIfChanged(askConflict: neverAsked)
	}
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .unchanged)
}

@Test func uploadWithWrongSizeOnPhoneFailsVerification() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10) { (local: InMemoryFileSystemProvider, device: InMemoryFileSystemProvider) -> any FileTransferring in
		PushTruncatingTransferrer(local: local, device: device)
	}
	try await env.sync.download()
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 20)
	_ = try await env.sync.syncIfChanged(askConflict: neverAsked)
	await #expect(throws: FileSystemError.verificationFailed(path: RemoteEditEnvironment.remotePath)) {
		try await env.sync.syncIfChanged(askConflict: neverAsked)
	}
}

@Test func reopenDownloadsAgainOnlyWhenPhoneChangedAndLocalCopyIsClean() async throws {
	let env: RemoteEditEnvironment = .make(remoteSize: 10)
	try await env.sync.download()
	#expect(try await env.sync.reopen() == false)
	try env.device.writeFile(RemoteEditEnvironment.remotePath, size: 40)
	#expect(try await env.sync.reopen() == true)
	#expect(try await env.local.itemInfo(RemoteEditEnvironment.localPath)?.size == 40)
	try env.device.writeFile(RemoteEditEnvironment.remotePath, size: 50)
	try env.local.writeFile(RemoteEditEnvironment.localPath, size: 41)
	#expect(try await env.sync.reopen() == false)
	#expect(try await env.local.itemInfo(RemoteEditEnvironment.localPath)?.size == 41)
}

@Test func missingLocalCopyIsTreatedAsUnchanged() async throws {
	let env: RemoteEditEnvironment = .make()
	try await env.sync.download()
	try await env.local.delete([RemoteEditEnvironment.localPath])
	#expect(try await env.sync.syncIfChanged(askConflict: neverAsked) == .unchanged)
}
