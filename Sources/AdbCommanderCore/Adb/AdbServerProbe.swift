import Foundation

public protocol AdbServerProbing: Sendable {
	func serverProtocolVersion() async throws -> Int?
}

public struct AdbServerProbe: AdbServerProbing {
	private let host: String
	private let port: UInt16
	private static let timeoutSeconds: Int = 2

	public init(host: String = "127.0.0.1", port: UInt16 = 5037) {
		self.host = host
		self.port = port
	}

	public func serverProtocolVersion() async throws -> Int? {
		let host: String = self.host
		let port: UInt16 = self.port
		return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int?, Error>) -> Void in
			DispatchQueue.global(qos: .userInitiated).async {
				do {
					continuation.resume(returning: try AdbServerProbe.queryBlocking(host: host, port: port))
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}

	private static func queryBlocking(host: String, port: UInt16) throws -> Int? {
		let descriptor: Int32 = socket(AF_INET, SOCK_STREAM, 0)
		guard descriptor >= 0 else {
			throw FileSystemError.commandFailed(message: "Cannot create socket")
		}
		defer {
			close(descriptor)
		}
		var timeout: timeval = timeval(tv_sec: timeoutSeconds, tv_usec: 0)
		setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
		setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
		var address: sockaddr_in = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = port.bigEndian
		address.sin_addr.s_addr = inet_addr(host)
		let connectResult: Int32 = withUnsafePointer(to: &address) { (pointer: UnsafePointer<sockaddr_in>) -> Int32 in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { (raw: UnsafePointer<sockaddr>) -> Int32 in
				connect(descriptor, raw, socklen_t(MemoryLayout<sockaddr_in>.size))
			}
		}
		if connectResult != 0 {
			if errno == ECONNREFUSED {
				return nil
			}
			throw FileSystemError.commandFailed(message: "Cannot connect to adb server: \(String(cString: strerror(errno)))")
		}
		let request: [UInt8] = Array("000chost:version".utf8)
		let written: Int = request.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int in
			write(descriptor, raw.baseAddress!, request.count)
		}
		guard written == request.count else {
			throw FileSystemError.commandFailed(message: "Cannot write to adb server")
		}
		let response: String = String(decoding: readAll(descriptor, maximum: 64), as: UTF8.self)
		guard response.hasPrefix("OKAY") else {
			throw FileSystemError.commandFailed(message: "adb server refused host:version: \(response)")
		}
		let payload: Substring = response.dropFirst(8)
		guard payload.count >= 4, let version: Int = Int(payload.prefix(4), radix: 16) else {
			throw FileSystemError.commandFailed(message: "Unrecognized adb server reply: \(response)")
		}
		return version
	}

	private static func readAll(_ descriptor: Int32, maximum: Int) -> [UInt8] {
		var buffer: [UInt8] = [UInt8](repeating: 0, count: maximum)
		var received: Int = 0
		while received < maximum {
			let count: Int = buffer.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Int in
				read(descriptor, raw.baseAddress!.advanced(by: received), maximum - received)
			}
			if count <= 0 {
				break
			}
			received += count
			if received >= 12 {
				break
			}
		}
		return Array(buffer.prefix(received))
	}
}
