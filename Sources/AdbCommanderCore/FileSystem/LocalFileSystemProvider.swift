import Foundation

public struct LocalFileSystemProvider: FileSystemProvider {
	public init() {
	}

	public func listDirectory(_ path: String) async throws -> [FileItem] {
		let names: [String]
		do {
			names = try FileManager.default.contentsOfDirectory(atPath: path)
		} catch {
			throw LocalFileSystemProvider.mapError(error, path: path)
		}
		var items: [FileItem] = []
		for name: String in names {
			if let item: FileItem = try readItem(RemotePath.join(path, name)) {
				items.append(item)
			}
		}
		return items
	}

	public func itemInfo(_ path: String) async throws -> FileItem? {
		return try readItem(path)
	}

	public func createDirectory(_ path: String) async throws {
		if try readItem(path) != nil {
			throw FileSystemError.alreadyExists(path: path)
		}
		do {
			try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
		} catch {
			throw LocalFileSystemProvider.mapError(error, path: path)
		}
	}

	public func delete(_ paths: [String]) async throws {
		for path: String in paths {
			do {
				try FileManager.default.trashItem(at: URL(filePath: path), resultingItemURL: nil)
			} catch {
				throw LocalFileSystemProvider.mapError(error, path: path)
			}
		}
	}

	public func rename(_ path: String, to newName: String) async throws {
		try FileNameValidator.validate(newName)
		let target: String = RemotePath.join(RemotePath.parent(path), newName)
		if try readItem(target) != nil {
			throw FileSystemError.alreadyExists(path: target)
		}
		do {
			try FileManager.default.moveItem(atPath: path, toPath: target)
		} catch {
			throw LocalFileSystemProvider.mapError(error, path: path)
		}
	}

	private func readItem(_ path: String) throws -> FileItem? {
		let attributes: [FileAttributeKey: Any]
		do {
			attributes = try FileManager.default.attributesOfItem(atPath: path)
		} catch {
			let mapped: FileSystemError = LocalFileSystemProvider.mapError(error, path: path)
			if case .notFound = mapped {
				return nil
			}
			throw mapped
		}
		let type: FileAttributeType? = attributes[.type] as? FileAttributeType
		let kind: FileItemKind
		switch type {
		case FileAttributeType.typeDirectory:
			kind = .directory
		case FileAttributeType.typeRegular:
			kind = .file
		case FileAttributeType.typeSymbolicLink:
			var isDirectory: ObjCBool = false
			let exists: Bool = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
			kind = .symlink(targetIsDirectory: exists && isDirectory.boolValue)
		default:
			kind = .other
		}
		let size: Int64 = (attributes[.size] as? NSNumber)?.int64Value ?? 0
		let modified: Date = (attributes[.modificationDate] as? Date) ?? Date(timeIntervalSince1970: 0)
		return FileItem(path: path, name: RemotePath.lastComponent(path), kind: kind, size: size, modified: modified, permissions: nil)
	}

	static func mapError(_ error: Error, path: String) -> FileSystemError {
		if let fileSystemError: FileSystemError = error as? FileSystemError {
			return fileSystemError
		}
		let nsError: NSError = error as NSError
		if nsError.domain == NSCocoaErrorDomain {
			switch nsError.code {
			case NSFileReadNoPermissionError, NSFileWriteNoPermissionError:
				return .permissionDenied(path: path)
			case NSFileReadNoSuchFileError, NSFileNoSuchFileError:
				return .notFound(path: path)
			case NSFileWriteFileExistsError:
				return .alreadyExists(path: path)
			case NSFileWriteOutOfSpaceError:
				return .noSpace(path: path)
			default:
				break
			}
		}
		if nsError.domain == NSPOSIXErrorDomain {
			switch Int32(nsError.code) {
			case EACCES, EPERM:
				return .permissionDenied(path: path)
			case ENOENT:
				return .notFound(path: path)
			case EEXIST:
				return .alreadyExists(path: path)
			case ENOSPC:
				return .noSpace(path: path)
			default:
				break
			}
		}
		return .commandFailed(message: nsError.localizedDescription)
	}
}
