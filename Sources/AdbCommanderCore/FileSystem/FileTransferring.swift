public protocol FileTransferring: Sendable {
	func push(localPath: String, remotePath: String) async throws
	func pull(remotePath: String, localPath: String) async throws
}

public struct AdbFileTransferrer: FileTransferring {
	private let client: AdbClient
	private let serial: String

	public init(client: AdbClient, serial: String) {
		self.client = client
		self.serial = serial
	}

	public func push(localPath: String, remotePath: String) async throws {
		try await client.push(serial: serial, localPath: localPath, remotePath: remotePath)
	}

	public func pull(remotePath: String, localPath: String) async throws {
		try await client.pull(serial: serial, remotePath: remotePath, localPath: localPath)
	}
}
