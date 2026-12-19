import Foundation
import Testing
@testable import AdbCommanderCore

@Test func selectedDeviceTurningUnauthorizedMapsToUnauthorized() {
	let device: AdbDevice = AdbDevice(serial: "S1", state: .unauthorized, model: "SM_A376B")
	#expect(DeviceStateMapper.state(devices: [device], selectedSerial: "S1") == .unauthorized(device))
}

@Test func selectedDeviceVanishingFallsBackToNoDevice() {
	#expect(DeviceStateMapper.state(devices: [], selectedSerial: "S1") == .noDevice)
	let other: AdbDevice = AdbDevice(serial: "S2", state: .device, model: nil)
	#expect(DeviceStateMapper.state(devices: [other], selectedSerial: "S1") == .ready(other))
}

@Test func offlineDeviceMapsToOffline() {
	let device: AdbDevice = AdbDevice(serial: "S1", state: .offline, model: nil)
	#expect(DeviceStateMapper.state(devices: [device], selectedSerial: nil) == .offline(device))
}

@Test func versionMismatchEmitsConflictWithoutCallingAdb() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [])
	let monitor: DeviceMonitor = DeviceMonitor(client: AdbClient(executable: "/x/adb", runner: runner), clientVersion: AdbVersion(protocolVersion: 41, release: "37.0.0"), probe: FakeServerProbe(version: 40), interval: .milliseconds(10))
	var iterator: AsyncStream<DeviceSnapshot>.Iterator = monitor.snapshots(selectedSerial: { () -> String? in nil }).makeAsyncIterator()
	let first: DeviceSnapshot? = await iterator.next()
	#expect(first?.state == .adbConflict(serverProtocolVersion: 40, clientVersion: AdbVersion(protocolVersion: 41, release: "37.0.0")))
	#expect(runner.calls.isEmpty)
}

@Test func matchingServerProducesReadySnapshot() async throws {
	let runner: FakeCommandRunner = FakeCommandRunner(results: [CommandResult(exitCode: 0, stdout: Data("List of devices attached\nS1 device model:X\n".utf8), stderr: Data())])
	let monitor: DeviceMonitor = DeviceMonitor(client: AdbClient(executable: "/x/adb", runner: runner), clientVersion: AdbVersion(protocolVersion: 41, release: "37.0.0"), probe: FakeServerProbe(version: 41), interval: .seconds(60))
	var iterator: AsyncStream<DeviceSnapshot>.Iterator = monitor.snapshots(selectedSerial: { () -> String? in "S1" }).makeAsyncIterator()
	let device: AdbDevice = AdbDevice(serial: "S1", state: .device, model: "X")
	#expect(await iterator.next() == DeviceSnapshot(devices: [device], state: .ready(device)))
}
