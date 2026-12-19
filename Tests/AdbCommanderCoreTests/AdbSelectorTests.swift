import Testing
@testable import AdbCommanderCore

@Test func selectorPrefersVersionMatchingRunningServer() {
	let studio: AdbCandidate = AdbCandidate(path: "/studio/adb", version: AdbVersion(protocolVersion: 41, release: "37.0.0"))
	let bundled: AdbCandidate = AdbCandidate(path: "/bundled/adb", version: AdbVersion(protocolVersion: 40, release: "35.0.0"))
	#expect(AdbSelector.select(candidates: [bundled, studio], serverProtocolVersion: 41) == .use(studio))
	#expect(AdbSelector.select(candidates: [bundled, studio], serverProtocolVersion: nil) == .use(bundled))
	#expect(AdbSelector.select(candidates: [bundled, studio], serverProtocolVersion: 39) == .conflict(serverProtocolVersion: 39, candidates: [bundled, studio]))
	#expect(AdbSelector.select(candidates: [], serverProtocolVersion: nil) == .noneFound)
}
