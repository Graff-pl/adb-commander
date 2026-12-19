public protocol FileSystemProvider: Sendable {
	func listDirectory(_ path: String) async throws -> [FileItem]
	func itemInfo(_ path: String) async throws -> FileItem?
	func createDirectory(_ path: String) async throws
	func delete(_ paths: [String]) async throws
	func rename(_ path: String, to newName: String) async throws
}

enum FileNameValidator {
	static func validate(_ name: String) throws {
		if name.isEmpty || name.contains("/") || name == "." || name == ".." {
			throw FileSystemError.invalidName(name)
		}
	}
}
