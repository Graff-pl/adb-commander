public enum ConflictChoice: Sendable, Hashable {
	case replace
	case skip
	case replaceAll
	case skipAll
	case cancel
}

public enum ConflictResolution: Sendable, Equatable {
	case replace
	case skip
	case cancel
}

public struct Conflict: Sendable, Equatable {
	public let sourcePath: String
	public let existing: FileItem

	public init(sourcePath: String, existing: FileItem) {
		self.sourcePath = sourcePath
		self.existing = existing
	}
}

public struct ConflictResolver: Sendable {
	private var rememberedResolution: ConflictResolution?

	public init() {
	}

	public mutating func resolve(_ conflict: Conflict, ask: @Sendable (Conflict) async -> ConflictChoice) async -> ConflictResolution {
		if let rememberedResolution: ConflictResolution = rememberedResolution {
			return rememberedResolution
		}
		switch await ask(conflict) {
		case .replace:
			return .replace
		case .skip:
			return .skip
		case .replaceAll:
			rememberedResolution = .replace
			return .replace
		case .skipAll:
			rememberedResolution = .skip
			return .skip
		case .cancel:
			return .cancel
		}
	}
}
