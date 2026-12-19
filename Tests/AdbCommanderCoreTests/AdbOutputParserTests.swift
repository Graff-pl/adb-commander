import Testing
@testable import AdbCommanderCore

@Test func parsesDevicesList() {
	let text: String = "List of devices attached\nRZGL41G21GK            device usb:1-1 product:a37xnaeea model:SM_A376B device:a37x transport_id:1\nemulator-5554 unauthorized transport_id:2\n\n"
	let devices: [AdbDevice] = AdbOutputParser.parseDevices(text)
	#expect(devices == [AdbDevice(serial: "RZGL41G21GK", state: .device, model: "SM_A376B"), AdbDevice(serial: "emulator-5554", state: .unauthorized, model: nil)])
	#expect(devices[0].displayName == "SM-A376B (RZGL41G21GK)")
	#expect(devices[1].displayName == "emulator-5554")
}

@Test func parsesVersion() {
	let text: String = "Android Debug Bridge version 1.0.41\nVersion 37.0.0-14910828\nInstalled as /x/adb\n"
	#expect(AdbOutputParser.parseVersion(text) == AdbVersion(protocolVersion: 41, release: "37.0.0-14910828"))
}

@Test func mapsNoSpaceError() {
	#expect(AdbOutputParser.mapError(stderr: "adb: error: failed to copy 'a' to '/sdcard/a': remote couldn't create file: No space left on device", path: "/sdcard/a") == .noSpace(path: "/sdcard/a"))
}

@Test func mapsTransportErrors() {
	#expect(AdbOutputParser.mapError(stderr: "adb: no devices/emulators found", path: nil) == .deviceDisconnected)
	#expect(AdbOutputParser.mapError(stderr: "adb: device 'RZGL41G21GK' not found", path: nil) == .deviceDisconnected)
	#expect(AdbOutputParser.mapError(stderr: "adb: device unauthorized.", path: nil) == .deviceUnauthorized)
	#expect(AdbOutputParser.mapError(stderr: "find: /data/: Permission denied", path: "/data") == .permissionDenied(path: "/data"))
	#expect(AdbOutputParser.mapError(stderr: "stat: '/sdcard/nope': No such file or directory", path: "/sdcard/nope") == .notFound(path: "/sdcard/nope"))
	#expect(AdbOutputParser.mapError(stderr: "something odd\n", path: nil) == .commandFailed(message: "something odd"))
}

@Test func mapsOperationNotPermittedToPermissionDenied() {
	#expect(AdbOutputParser.mapError(stderr: "adb: error: failed to copy 'a' to '/sdcard/x/line\nbreak.txt': remote couldn't create file: Operation not permitted", path: "/sdcard/x/line\nbreak.txt") == .permissionDenied(path: "/sdcard/x/line\nbreak.txt"))
}
