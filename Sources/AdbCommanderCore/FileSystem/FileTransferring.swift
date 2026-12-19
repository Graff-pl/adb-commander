public protocol FileTransferring: Sendable {
	func push(localPath: String, remotePath: String) async throws
	func pull(remotePath: String, localPath: String) async throws
}

public struct AdbServerGuard: Sendable {
	public let probe: any AdbServerProbing
	public let expectedProtocolVersion: Int

	public init(probe: any AdbServerProbing, expectedProtocolVersion: Int) {
		self.probe = probe
		self.expectedProtocolVersion = expectedProtocolVersion
	}
}

public struct AdbFileTransferrer: FileTransferring {
	private let client: AdbClient
	private let serial: String
	private let serverGuard: AdbServerGuard?

	public init(client: AdbClient, serial: String, serverGuard: AdbServerGuard? = nil) {
		self.client = client
		self.serial = serial
		self.serverGuard = serverGuard
	}

	public func push(localPath: String, remotePath: String) async throws {
		try await checkServer()
		try await client.push(serial: serial, localPath: localPath, remotePath: remotePath)
	}

	public func pull(remotePath: String, localPath: String) async throws {
		try await checkServer()
		try await client.pull(serial: serial, remotePath: remotePath, localPath: localPath)
	}

	private func checkServer() async throws {
		guard let serverGuard: AdbServerGuard = serverGuard, let running: Int = try await serverGuard.probe.serverProtocolVersion() else {
			return
		}
		if running != serverGuard.expectedProtocolVersion {
			throw FileSystemError.adbServerConflict(serverProtocolVersion: running)
		}
	}
}
