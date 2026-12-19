public enum FileSystemError: Error, Sendable, Equatable {
	case permissionDenied(path: String)
	case notFound(path: String)
	case alreadyExists(path: String)
	case noSpace(path: String)
	case deviceDisconnected
	case deviceUnauthorized
	case outsideSandbox(path: String)
	case verificationFailed(path: String)
	case invalidName(String)
	case adbServerConflict(serverProtocolVersion: Int)
	case commandFailed(message: String)
}
