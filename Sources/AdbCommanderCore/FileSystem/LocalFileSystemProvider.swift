import Foundation

public struct LocalFileSystemProvider: FileSystemProvider {
	public init() {
	}

	@concurrent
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

	@concurrent
	public func itemInfo(_ path: String) async throws -> FileItem? {
		return try readItem(path)
	}

	@concurrent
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

	@concurrent
	public func delete(_ paths: [String]) async throws {
		for path: String in paths {
			do {
				try FileManager.default.trashItem(at: URL(filePath: path), resultingItemURL: nil)
			} catch {
				throw LocalFileSystemProvider.mapError(error, path: path)
			}
		}
	}

	@concurrent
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
		var info: stat = stat()
		if lstat(path, &info) != 0 {
			let code: Int32 = errno
			if code == ENOENT || code == ENOTDIR {
				return nil
			}
			throw LocalFileSystemProvider.mapError(NSError(domain: NSPOSIXErrorDomain, code: Int(code)), path: path)
		}
		let kind: FileItemKind
		switch info.st_mode & S_IFMT {
		case S_IFDIR:
			kind = .directory
		case S_IFREG:
			kind = .file
		case S_IFLNK:
			var target: stat = stat()
			let targetIsDirectory: Bool = fstatat(AT_FDCWD, path, &target, 0) == 0 && (target.st_mode & S_IFMT) == S_IFDIR
			kind = .symlink(targetIsDirectory: targetIsDirectory)
		default:
			kind = .other
		}
		let modified: Date = Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec) + TimeInterval(info.st_mtimespec.tv_nsec) / 1_000_000_000)
		return FileItem(path: path, name: RemotePath.lastComponent(path), kind: kind, size: Int64(info.st_size), modified: modified, permissions: nil)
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
