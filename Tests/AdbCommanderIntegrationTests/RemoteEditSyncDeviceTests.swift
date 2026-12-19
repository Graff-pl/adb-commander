import Foundation
import Testing
@testable import AdbCommanderCore

private actor ConflictLog {
	private(set) var conflicts: [RemoteEditConflict] = []

	nonisolated var uploadAlways: @Sendable (RemoteEditConflict) async -> RemoteEditConflictChoice {
		return { (conflict: RemoteEditConflict) -> RemoteEditConflictChoice in
			await self.append(conflict)
			return .upload
		}
	}

	private func append(_ conflict: RemoteEditConflict) {
		conflicts.append(conflict)
	}
}

extension DeviceRoundTripTests {
	private func remoteText(_ path: String) async throws -> String {
		let result: CommandResult = try await IntegrationEnvironment.client.shell(serial: IntegrationEnvironment.serial ?? "", script: "cat -- \(AndroidShell.quote(path))")
		return result.stdoutText
	}

	@Test func editedCopyIsSentBackAndPhoneChangeIsDetected() async throws {
		let run: IntegrationRun = try await IntegrationRun.start()
		let sourceDir: String = try run.makeLocalFiles(["notes ż.txt"], size: 0)
		try Data("one".utf8).write(to: URL(filePath: RemotePath.join(sourceDir, "notes ż.txt")))
		let remotePath: String = RemotePath.join(run.remoteDir, "notes ż.txt")
		try await IntegrationEnvironment.transferrer.push(localPath: RemotePath.join(sourceDir, "notes ż.txt"), remotePath: remotePath)
		let cache: RemoteFileCache = RemoteFileCache(rootDirectory: RemotePath.join(run.localRoot, "cache"))
		let localPath: String = try cache.prepareLocalPath(serial: IntegrationEnvironment.serial ?? "", remotePath: remotePath)
		let sync: RemoteEditSync = RemoteEditSync(remotePath: remotePath, localPath: localPath, localProvider: LocalFileSystemProvider(), deviceProvider: run.device, transferrer: IntegrationEnvironment.transferrer)
		let log: ConflictLog = ConflictLog()

		try await sync.download()
		#expect(try String(contentsOfFile: localPath, encoding: .utf8) == "one")
		#expect(try await sync.syncIfChanged(askConflict: log.uploadAlways) == .unchanged)

		try Data("second version".utf8).write(to: URL(filePath: localPath))
		#expect(try await sync.syncIfChanged(askConflict: log.uploadAlways) == .pending)
		#expect(try await sync.syncIfChanged(askConflict: log.uploadAlways) == .uploaded)
		#expect(try await remoteText(remotePath) == "second version")
		#expect(try await sync.syncIfChanged(askConflict: log.uploadAlways) == .unchanged)

		_ = try await IntegrationEnvironment.client.shell(serial: IntegrationEnvironment.serial ?? "", script: "printf changed > \(AndroidShell.quote(remotePath))")
		#expect(try await sync.reopen() == true)
		#expect(try String(contentsOfFile: localPath, encoding: .utf8) == "changed")

		_ = try await IntegrationEnvironment.client.shell(serial: IntegrationEnvironment.serial ?? "", script: "printf 'changed on phone' > \(AndroidShell.quote(remotePath))")
		try Data("third".utf8).write(to: URL(filePath: localPath))
		#expect(try await sync.syncIfChanged(askConflict: log.uploadAlways) == .pending)
		#expect(try await sync.syncIfChanged(askConflict: log.uploadAlways) == .uploaded)
		#expect(await log.conflicts == [.remoteModified])
		#expect(try await remoteText(remotePath) == "third")
		try await run.finish()
	}
}
