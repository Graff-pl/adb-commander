import Testing
@testable import AdbCommanderCore

@Test func probeReadsServerVersion() async throws {
	let server: FakeAdbHostServer = try FakeAdbHostServer.start(reply: "OKAY00040029")
	let version: Int? = try await AdbServerProbe(port: server.port).serverProtocolVersion()
	#expect(version == 41)
	#expect(server.receivedRequest == "000chost:version")
}

@Test func probeReturnsNilWhenNoServer() async throws {
	let port: UInt16 = try FreePort.reserveAndRelease()
	#expect(try await AdbServerProbe(port: port).serverProtocolVersion() == nil)
}

@Test func probeThrowsOnFailReply() async throws {
	let server: FakeAdbHostServer = try FakeAdbHostServer.start(reply: "FAIL0004oops")
	await #expect(throws: FileSystemError.self) {
		_ = try await AdbServerProbe(port: server.port).serverProtocolVersion()
	}
}
