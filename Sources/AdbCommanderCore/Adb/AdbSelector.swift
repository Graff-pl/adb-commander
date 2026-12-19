public struct AdbCandidate: Sendable, Equatable, Hashable {
	public let path: String
	public let version: AdbVersion

	public init(path: String, version: AdbVersion) {
		self.path = path
		self.version = version
	}
}

public enum AdbSelection: Sendable, Equatable {
	case use(AdbCandidate)
	case conflict(serverProtocolVersion: Int, candidates: [AdbCandidate])
	case noneFound
}

public enum AdbSelector {
	public static func select(candidates: [AdbCandidate], serverProtocolVersion: Int?) -> AdbSelection {
		guard let first: AdbCandidate = candidates.first else {
			return .noneFound
		}
		guard let serverProtocolVersion: Int = serverProtocolVersion else {
			return .use(first)
		}
		if let matching: AdbCandidate = candidates.first(where: { (candidate: AdbCandidate) -> Bool in candidate.version.protocolVersion == serverProtocolVersion }) {
			return .use(matching)
		}
		return .conflict(serverProtocolVersion: serverProtocolVersion, candidates: candidates)
	}
}
