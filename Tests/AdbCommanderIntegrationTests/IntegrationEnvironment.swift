import Foundation
@testable import AdbCommanderCore

enum IntegrationEnvironment {
	static let sandboxRoot: String = "/sdcard/adb-commander-test"
	static let serial: String? = ProcessInfo.processInfo.environment["ADB_COMMANDER_TEST_SERIAL"]

	static let adbPath: String? = AdbExecutableLocator(
		overridePath: nil,
		environment: ProcessInfo.processInfo.environment,
		homeDirectory: NSHomeDirectory(),
		bundledPath: nil,
		isExecutable: { (path: String) -> Bool in FileManager.default.isExecutableFile(atPath: path) },
		resolveRealPath: { (path: String) -> String in URL(filePath: path).resolvingSymlinksInPath().path }
	).candidates().first

	static let isDeviceAvailable: Bool = {
		guard let serial: String = serial, let adbPath: String = adbPath else {
			return false
		}
		let process: Process = Process()
		process.executableURL = URL(filePath: adbPath)
		process.arguments = ["devices"]
		let pipe: Pipe = Pipe()
		process.standardOutput = pipe
		process.standardError = FileHandle.nullDevice
		do {
			try process.run()
		} catch {
			return false
		}
		let output: String = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
		process.waitUntilExit()
		return AdbOutputParser.parseDevices(output).contains(AdbDevice(serial: serial, state: .device, model: nil))
	}()

	static let isLargeTestEnabled: Bool = isDeviceAvailable && ProcessInfo.processInfo.environment["ADB_COMMANDER_TEST_LARGE"] == "1"

	static var client: AdbClient {
		return AdbClient(executable: adbPath ?? "/usr/bin/false", runner: ProcessCommandRunner())
	}

	static var resolveDeviceRealPath: @Sendable (String) async throws -> String {
		let client: AdbClient = client
		let serial: String = serial ?? ""
		return { (path: String) -> String in
			let result: CommandResult = try await client.shell(serial: serial, script: "readlink -f -- \(AndroidShell.quote(path))")
			let resolved: String = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
			if result.exitCode != 0 || resolved.isEmpty {
				throw FileSystemError.commandFailed(message: "readlink failed for \(path): \(result.stderrText)")
			}
			return resolved
		}
	}

	static var device: PathSandboxedFileSystemProvider {
		return PathSandboxedFileSystemProvider(wrapping: AdbFileSystemProvider(client: client, serial: serial ?? ""), sandboxRoot: sandboxRoot, resolveRealPath: resolveDeviceRealPath)
	}

	static var transferrer: PathSandboxedFileTransferrer {
		return PathSandboxedFileTransferrer(wrapping: AdbFileTransferrer(client: client, serial: serial ?? ""), remoteSandboxRoot: sandboxRoot, resolveRealPath: resolveDeviceRealPath)
	}

	static func freeKilobytesOnSdcard() async throws -> Int64 {
		let result: CommandResult = try await client.shell(serial: serial ?? "", script: "df -k /sdcard")
		let lines: [Substring] = result.stdoutText.split(separator: "\n")
		guard lines.count >= 2 else {
			return 0
		}
		let fields: [Substring] = lines[1].split(separator: " ", omittingEmptySubsequences: true)
		guard fields.count >= 4, let available: Int64 = Int64(fields[3]) else {
			return 0
		}
		return available
	}
}

struct IntegrationRun {
	let remoteDir: String
	let localRoot: String
	let device: PathSandboxedFileSystemProvider
	let service: TransferService

	static func start() async throws -> IntegrationRun {
		let device: PathSandboxedFileSystemProvider = IntegrationEnvironment.device
		do {
			try await device.createDirectory(IntegrationEnvironment.sandboxRoot)
		} catch FileSystemError.alreadyExists {
		}
		let remoteDir: String = RemotePath.join(IntegrationEnvironment.sandboxRoot, UUID().uuidString)
		try await device.createDirectory(remoteDir)
		let localRoot: String = RemotePath.join(FileManager.default.temporaryDirectory.path, "adb-commander-integration/\(UUID().uuidString)")
		try FileManager.default.createDirectory(atPath: localRoot, withIntermediateDirectories: true)
		let service: TransferService = TransferService(localProvider: LocalFileSystemProvider(), deviceProvider: device, transferrer: IntegrationEnvironment.transferrer)
		return IntegrationRun(remoteDir: remoteDir, localRoot: localRoot, device: device, service: service)
	}

	func makeLocalFiles(_ names: [String], size: Int) throws -> String {
		let directory: String = RemotePath.join(localRoot, "src-\(UUID().uuidString.prefix(8))")
		try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: false)
		let content: Data = Data(repeating: 0x41, count: size)
		for name: String in names {
			try content.write(to: URL(filePath: RemotePath.join(directory, name)))
		}
		return directory
	}

	func makeLocalEmptyDirectory() throws -> String {
		let directory: String = RemotePath.join(localRoot, "dst-\(UUID().uuidString.prefix(8))")
		try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: false)
		return directory
	}

	func finish() async throws {
		try? FileManager.default.removeItem(atPath: localRoot)
		try await device.delete([IntegrationEnvironment.sandboxRoot])
	}
}
