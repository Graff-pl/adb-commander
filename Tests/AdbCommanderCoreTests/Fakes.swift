import Foundation
@testable import AdbCommanderCore

enum Fixture {
	static func text(_ name: String) throws -> String {
		guard let url: URL = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures") else {
			throw FileSystemError.notFound(path: name)
		}
		return try String(contentsOf: url, encoding: .utf8)
	}
}

final class FakeCommandRunner: CommandRunning, @unchecked Sendable {
	struct Call: Equatable {
		let executable: String
		let arguments: [String]
	}

	private let lock: NSLock = NSLock()
	private var pendingResults: [CommandResult]
	private var recordedCalls: [Call] = []

	init(results: [CommandResult]) {
		self.pendingResults = results
	}

	var calls: [Call] {
		return lock.withLock { () -> [Call] in recordedCalls }
	}

	func run(executable: String, arguments: [String]) async throws -> CommandResult {
		return lock.withLock { () -> CommandResult in
			recordedCalls.append(Call(executable: executable, arguments: arguments))
			if pendingResults.isEmpty {
				return CommandResult(exitCode: 0, stdout: Data(), stderr: Data())
			}
			return pendingResults.removeFirst()
		}
	}
}
