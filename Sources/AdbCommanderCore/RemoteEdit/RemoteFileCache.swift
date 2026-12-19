import Foundation

public struct RemoteFileCache: Sendable {
	public let rootDirectory: String

	public init(rootDirectory: String) {
		self.rootDirectory = rootDirectory
	}

	public static func session(baseDirectory: String, processIdentifier: Int32) -> RemoteFileCache {
		return RemoteFileCache(rootDirectory: RemotePath.join(baseDirectory, String(processIdentifier)))
	}

	public func localPath(serial: String, remotePath: String) throws -> String {
		guard let normalized: String = RemotePath.normalize(remotePath), normalized != "/" else {
			throw FileSystemError.invalidName(remotePath)
		}
		return RemotePath.join(rootDirectory, RemoteFileCache.directoryName(forSerial: serial)) + normalized
	}

	public func prepareLocalPath(serial: String, remotePath: String) throws -> String {
		let path: String = try localPath(serial: serial, remotePath: remotePath)
		do {
			try FileManager.default.createDirectory(atPath: RemotePath.parent(path), withIntermediateDirectories: true)
		} catch {
			throw FileSystemError.commandFailed(message: error.localizedDescription)
		}
		return path
	}

	public func removeAll() throws {
		guard FileManager.default.fileExists(atPath: rootDirectory) else {
			return
		}
		do {
			try FileManager.default.removeItem(atPath: rootDirectory)
		} catch {
			throw FileSystemError.commandFailed(message: error.localizedDescription)
		}
	}

	@discardableResult
	public static func removeStaleSessions(in baseDirectory: String, currentProcess: Int32, isProcessAlive: (Int32) -> Bool) throws -> [String] {
		guard FileManager.default.fileExists(atPath: baseDirectory) else {
			return []
		}
		var removed: [String] = []
		for name: String in try FileManager.default.contentsOfDirectory(atPath: baseDirectory).sorted() {
			guard let pid: Int32 = Int32(name), pid != currentProcess, !isProcessAlive(pid) else {
				continue
			}
			try FileManager.default.removeItem(atPath: RemotePath.join(baseDirectory, name))
			removed.append(name)
		}
		return removed
	}

	private static func directoryName(forSerial serial: String) -> String {
		let sanitized: String = serial.replacingOccurrences(of: "/", with: "_")
		if sanitized.isEmpty || sanitized == "." || sanitized == ".." {
			return "_"
		}
		return sanitized
	}
}
