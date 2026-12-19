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

enum FreePort {
	static func reserveAndRelease() throws -> UInt16 {
		let descriptor: Int32 = socket(AF_INET, SOCK_STREAM, 0)
		guard descriptor >= 0 else {
			throw FileSystemError.commandFailed(message: "socket failed")
		}
		defer {
			close(descriptor)
		}
		var address: sockaddr_in = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = 0
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		let bindResult: Int32 = withUnsafePointer(to: &address) { (pointer: UnsafePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafePointer<sockaddr>) -> Int32 in
				bind(descriptor, raw, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		guard bindResult == 0 else {
			throw FileSystemError.commandFailed(message: "bind failed")
		}
		var length: socklen_t = socklen_t(MemoryLayout<sockaddr_in>.size)
		_ = withUnsafeMutablePointer(to: &address) { (pointer: UnsafeMutablePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafeMutablePointer<sockaddr>) -> Int32 in
				getsockname(descriptor, raw, &length)
			}
		}
		return UInt16(bigEndian: address.sin_port)
	}
}

final class FakeAdbHostServer: @unchecked Sendable {
	let port: UInt16
	private let descriptor: Int32
	private let lock: NSLock = NSLock()
	private var request: String = ""
	private let finished: DispatchSemaphore = DispatchSemaphore(value: 0)

	private init(descriptor: Int32, port: UInt16) {
		self.descriptor = descriptor
		self.port = port
	}

	static func start(reply: String) throws -> FakeAdbHostServer {
		let descriptor: Int32 = socket(AF_INET, SOCK_STREAM, 0)
		var reuse: Int32 = 1
		setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
		var address: sockaddr_in = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = 0
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		_ = withUnsafePointer(to: &address) { (pointer: UnsafePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafePointer<sockaddr>) -> Int32 in
				bind(descriptor, raw, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		listen(descriptor, 1)
		var length: socklen_t = socklen_t(MemoryLayout<sockaddr_in>.size)
		_ = withUnsafeMutablePointer(to: &address) { (pointer: UnsafeMutablePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafeMutablePointer<sockaddr>) -> Int32 in
				getsockname(descriptor, raw, &length)
			}
		}
		let server: FakeAdbHostServer = FakeAdbHostServer(descriptor: descriptor, port: UInt16(bigEndian: address.sin_port))
		DispatchQueue.global().async {
			server.serveOnce(reply: reply)
		}
		return server
	}

	var receivedRequest: String {
		finished.wait()
		return lock.withLock { () -> String in request }
	}

	private func serveOnce(reply: String) {
		let client: Int32 = accept(descriptor, nil, nil)
		var buffer: [UInt8] = [UInt8](repeating: 0, count: 16)
		var received: Int = 0
		while received < 16 {
			let count: Int = buffer.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Int in
				read(client, raw.baseAddress!.advanced(by: received), 16 - received)
			}
			if count <= 0 {
				break
			}
			received += count
		}
		lock.withLock {
			request = String(decoding: buffer.prefix(received), as: UTF8.self)
		}
		let bytes: [UInt8] = Array(reply.utf8)
		_ = bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int in
			write(client, raw.baseAddress!, bytes.count)
		}
		close(client)
		close(descriptor)
		finished.signal()
	}
}
