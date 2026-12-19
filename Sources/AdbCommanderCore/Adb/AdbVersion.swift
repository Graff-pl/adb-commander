public struct AdbVersion: Sendable, Equatable, Hashable {
	public let protocolVersion: Int
	public let release: String

	public init(protocolVersion: Int, release: String) {
		self.protocolVersion = protocolVersion
		self.release = release
	}
}
