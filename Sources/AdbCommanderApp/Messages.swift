import AdbCommanderCore
import Foundation

enum Messages {
	static func text(for error: Error) -> String {
		guard let error: FileSystemError = error as? FileSystemError else {
			return error.localizedDescription
		}
		switch error {
		case .permissionDenied(let path):
			return String(format: String(localized: "Permission denied: %@", bundle: .localization), path)
		case .notFound(let path):
			return String(format: String(localized: "Not found: %@", bundle: .localization), path)
		case .alreadyExists(let path):
			return String(format: String(localized: "An item with this name already exists: %@", bundle: .localization), path)
		case .noSpace(let path):
			return String(format: String(localized: "Not enough free space: %@", bundle: .localization), path)
		case .deviceDisconnected:
			return String(localized: "The phone was disconnected.", bundle: .localization)
		case .deviceUnauthorized:
			return String(localized: "The phone did not authorize this Mac. Unlock it and accept the USB debugging prompt.", bundle: .localization)
		case .outsideSandbox(let path):
			return String(format: String(localized: "Operation outside the allowed folder: %@", bundle: .localization), path)
		case .verificationFailed(let path):
			return String(format: String(localized: "The copied file has a different size: %@", bundle: .localization), path)
		case .invalidName(let name):
			return String(format: String(localized: "Invalid name: “%@”", bundle: .localization), name)
		case .adbServerConflict(let serverProtocolVersion):
			return String(format: String(localized: "Another tool replaced the adb server (server protocol %d). The operation was stopped.", bundle: .localization), serverProtocolVersion)
		case .commandFailed(let message):
			return message
		}
	}
}
