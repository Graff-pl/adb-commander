import Foundation

public struct CommandResult: Sendable, Equatable {
	public let exitCode: Int32
	public let stdout: Data
	public let stderr: Data

	public init(exitCode: Int32, stdout: Data, stderr: Data) {
		self.exitCode = exitCode
		self.stdout = stdout
		self.stderr = stderr
	}

	public var stdoutText: String {
		return String(decoding: stdout, as: UTF8.self)
	}

	public var stderrText: String {
		return String(decoding: stderr, as: UTF8.self)
	}
}

public protocol CommandRunning: Sendable {
	func run(executable: String, arguments: [String]) async throws -> CommandResult
}

public struct ProcessCommandRunner: CommandRunning {
	public init() {
	}

	public func run(executable: String, arguments: [String]) async throws -> CommandResult {
		let execution: ProcessExecution = ProcessExecution(executable: executable, arguments: arguments)
		let result: CommandResult = try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CommandResult, Error>) -> Void in
				DispatchQueue.global(qos: .userInitiated).async {
					do {
						continuation.resume(returning: try execution.runBlocking())
					} catch {
						continuation.resume(throwing: error)
					}
				}
			}
		} onCancel: {
			execution.cancel()
		}
		if execution.wasCancelled {
			throw CancellationError()
		}
		return result
	}
}

private final class ProcessExecution: @unchecked Sendable {
	private let lock: NSLock = NSLock()
	private let process: Process = Process()
	private var isCancelled: Bool = false

	init(executable: String, arguments: [String]) {
		process.executableURL = URL(filePath: executable)
		process.arguments = arguments
		process.standardInput = FileHandle.nullDevice
	}

	var wasCancelled: Bool {
		lock.lock()
		defer {
			lock.unlock()
		}
		return isCancelled
	}

	func cancel() {
		lock.lock()
		defer {
			lock.unlock()
		}
		isCancelled = true
		if process.isRunning {
			process.terminate()
		}
	}

	func runBlocking() throws -> CommandResult {
		let stdoutPipe: Pipe = Pipe()
		let stderrPipe: Pipe = Pipe()
		process.standardOutput = stdoutPipe
		process.standardError = stderrPipe
		lock.lock()
		if isCancelled {
			lock.unlock()
			throw CancellationError()
		}
		do {
			try process.run()
		} catch {
			lock.unlock()
			throw FileSystemError.commandFailed(message: error.localizedDescription)
		}
		lock.unlock()
		let stderrBox: DataBox = DataBox()
		let stderrGroup: DispatchGroup = DispatchGroup()
		stderrGroup.enter()
		DispatchQueue.global(qos: .userInitiated).async {
			stderrBox.data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
			stderrGroup.leave()
		}
		let stdoutData: Data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
		stderrGroup.wait()
		process.waitUntilExit()
		return CommandResult(exitCode: process.terminationStatus, stdout: stdoutData, stderr: stderrBox.data)
	}
}

private final class DataBox: @unchecked Sendable {
	var data: Data = Data()
}
