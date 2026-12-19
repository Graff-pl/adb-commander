public struct AdbFileSystemProvider: FileSystemProvider {
	private let client: AdbClient
	private let serial: String

	public init(client: AdbClient, serial: String) {
		self.client = client
		self.serial = serial
	}

	@concurrent
	public func listDirectory(_ path: String) async throws -> [FileItem] {
		let result: CommandResult = try await client.shell(serial: serial, script: DeviceListingCommand.listScript(directory: path))
		let items: [FileItem] = DeviceListingParser.parse(result.stdoutText, directory: path)
		if result.exitCode != 0 && items.isEmpty {
			throw AdbOutputParser.mapError(stderr: result.stderrText, path: path)
		}
		return items
	}

	@concurrent
	public func itemInfo(_ path: String) async throws -> FileItem? {
		let result: CommandResult = try await client.shell(serial: serial, script: DeviceListingCommand.statScript(path: path))
		if result.exitCode != 0 {
			if result.stderrText.contains("No such file or directory") {
				return nil
			}
			if let item: FileItem = DeviceListingParser.parseSingle(result.stdoutText, path: path) {
				return item
			}
			throw AdbOutputParser.mapError(stderr: result.stderrText, path: path)
		}
		return DeviceListingParser.parseSingle(result.stdoutText, path: path)
	}

	public func createDirectory(_ path: String) async throws {
		let quoted: String = AndroidShell.quote(path)
		try await runScript("[ -e \(quoted) ] && { echo 'File exists' >&2; exit 1; }; mkdir -p -- \(quoted)", path: path)
	}

	public func delete(_ paths: [String]) async throws {
		if paths.isEmpty {
			return
		}
		let quoted: String = paths.map { (path: String) -> String in AndroidShell.quote(path) }.joined(separator: " ")
		try await runScript("rm -rf -- \(quoted)", path: paths[0])
	}

	public func rename(_ path: String, to newName: String) async throws {
		try FileNameValidator.validate(newName)
		let target: String = RemotePath.join(RemotePath.parent(path), newName)
		let quotedTarget: String = AndroidShell.quote(target)
		try await runScript("[ -e \(quotedTarget) ] && { echo 'File exists' >&2; exit 1; }; mv -- \(AndroidShell.quote(path)) \(quotedTarget)", path: target)
	}

	private func runScript(_ script: String, path: String) async throws {
		let result: CommandResult = try await client.shell(serial: serial, script: script)
		if result.exitCode != 0 {
			throw AdbOutputParser.mapError(stderr: result.stderrText, path: path)
		}
	}
}
