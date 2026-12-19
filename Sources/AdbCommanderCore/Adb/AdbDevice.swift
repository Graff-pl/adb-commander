public enum AdbDeviceState: Sendable, Hashable {
	case device
	case unauthorized
	case offline
	case other(String)
}

public struct AdbDevice: Sendable, Hashable {
	public let serial: String
	public let state: AdbDeviceState
	public let model: String?

	public init(serial: String, state: AdbDeviceState, model: String?) {
		self.serial = serial
		self.state = state
		self.model = model
	}

	public var displayName: String {
		guard let model: String = model else {
			return serial
		}
		return model.map { (character: Character) -> String in character == "_" ? "-" : String(character) }.joined() + " (\(serial))"
	}
}
