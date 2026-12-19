import Foundation

public enum AdbOutputParser {
	public static func parseDevices(_ text: String) -> [AdbDevice] {
		var devices: [AdbDevice] = []
		for line: Substring in text.split(separator: "\n") {
			if line.hasPrefix("List of devices") || line.hasPrefix("*") {
				continue
			}
			let fields: [Substring] = line.split(whereSeparator: { (character: Character) -> Bool in character == " " || character == "\t" })
			guard fields.count >= 2 else {
				continue
			}
			let state: AdbDeviceState
			switch fields[1] {
			case "device":
				state = .device
			case "unauthorized":
				state = .unauthorized
			case "offline":
				state = .offline
			default:
				state = .other(String(fields[1]))
			}
			let model: String? = fields.dropFirst(2).first { (field: Substring) -> Bool in field.hasPrefix("model:") }.map { (field: Substring) -> String in String(field.dropFirst("model:".count)) }
			devices.append(AdbDevice(serial: String(fields[0]), state: state, model: model))
		}
		return devices
	}

	public static func parseVersion(_ text: String) -> AdbVersion? {
		var protocolVersion: Int?
		var release: String = ""
		for line: Substring in text.split(separator: "\n") {
			if line.hasPrefix("Android Debug Bridge version ") {
				let version: Substring = line.dropFirst("Android Debug Bridge version ".count)
				protocolVersion = version.split(separator: ".").last.flatMap { (part: Substring) -> Int? in Int(part.trimmingCharacters(in: .whitespaces)) }
			}
			if line.hasPrefix("Version ") {
				release = String(line.dropFirst("Version ".count)).trimmingCharacters(in: .whitespaces)
			}
		}
		guard let protocolVersion: Int = protocolVersion else {
			return nil
		}
		return AdbVersion(protocolVersion: protocolVersion, release: release)
	}

	public static func mapError(stderr: String, path: String?) -> FileSystemError {
		let text: String = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
		let resolvedPath: String = path ?? ""
		if text.contains("unauthorized") {
			return .deviceUnauthorized
		}
		if text.contains("no devices/emulators found") || text.contains("device offline") || (text.contains("device") && text.contains("not found")) {
			return .deviceDisconnected
		}
		if text.contains("No space left on device") {
			return .noSpace(path: resolvedPath)
		}
		if text.contains("Permission denied") || text.contains("Read-only file system") || text.contains("Operation not permitted") {
			return .permissionDenied(path: resolvedPath)
		}
		if text.contains("No such file or directory") {
			return .notFound(path: resolvedPath)
		}
		if text.contains("File exists") {
			return .alreadyExists(path: resolvedPath)
		}
		return .commandFailed(message: text)
	}

	static func isTransportError(_ stderr: String) -> Bool {
		let error: FileSystemError = mapError(stderr: stderr, path: nil)
		return error == .deviceDisconnected || error == .deviceUnauthorized
	}
}
