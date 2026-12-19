import AdbCommanderCore
import Foundation

@MainActor
final class AdbSession {
	enum Resolution: Equatable {
		case resolving
		case ready(AdbCandidate)
		case conflict(serverProtocolVersion: Int, candidates: [AdbCandidate])
		case noneFound
	}

	private(set) var resolution: Resolution = .resolving
	private(set) var candidates: [AdbCandidate] = []
	private(set) var client: AdbClient?
	private(set) var snapshot: DeviceSnapshot = DeviceSnapshot(devices: [], state: .noDevice)
	private var observers: [() -> Void] = []
	private var monitorTask: Task<Void, Never>?

	var activeVersion: AdbVersion? {
		if case .ready(let candidate) = resolution {
			return candidate.version
		}
		return nil
	}

	func addObserver(_ observer: @escaping () -> Void) {
		observers.append(observer)
	}

	func start() {
		Task {
			await resolve()
		}
	}

	func resolve() async {
		monitorTask?.cancel()
		monitorTask = nil
		client = nil
		resolution = .resolving
		notify()
		var found: [AdbCandidate] = []
		for path: String in makeLocator().candidates() {
			if let version: AdbVersion = try? await AdbClient(executable: path, runner: ProcessCommandRunner()).version() {
				found.append(AdbCandidate(path: path, version: version))
			}
		}
		candidates = found
		let serverVersion: Int? = (try? await AdbServerProbe().serverProtocolVersion()) ?? nil
		switch AdbSelector.select(candidates: found, serverProtocolVersion: serverVersion) {
		case .use(let candidate):
			resolution = .ready(candidate)
			let readyClient: AdbClient = AdbClient(executable: candidate.path, runner: ProcessCommandRunner())
			client = readyClient
			startMonitor(client: readyClient, version: candidate.version)
		case .conflict(let serverProtocolVersion, let conflicting):
			resolution = .conflict(serverProtocolVersion: serverProtocolVersion, candidates: conflicting)
			snapshot = DeviceSnapshot(devices: [], state: .adbConflict(serverProtocolVersion: serverProtocolVersion, clientVersion: conflicting[0].version))
		case .noneFound:
			resolution = .noneFound
			snapshot = DeviceSnapshot(devices: [], state: .error(String(localized: "adb not found. Set its path in Settings.", bundle: .localization)))
		}
		notify()
	}

	func restartServer() async throws {
		let executable: String? = client?.executable ?? candidates.first?.path
		guard let executable: String = executable else {
			return
		}
		let restartingClient: AdbClient = AdbClient(executable: executable, runner: ProcessCommandRunner())
		try await restartingClient.killServer()
		try await restartingClient.startServer()
		await resolve()
	}

	func selectDevice(serial: String) {
		AppSettings.selectedSerial = serial
		snapshot = DeviceSnapshot(devices: snapshot.devices, state: DeviceStateMapper.state(devices: snapshot.devices, selectedSerial: serial))
		notify()
	}

	private func startMonitor(client: AdbClient, version: AdbVersion) {
		let monitor: DeviceMonitor = DeviceMonitor(client: client, clientVersion: version, probe: AdbServerProbe())
		monitorTask = Task { [weak self] in
			let stream: AsyncStream<DeviceSnapshot> = monitor.snapshots(selectedSerial: { () -> String? in
				UserDefaults.standard.string(forKey: AppSettings.selectedSerialKey)
			})
			for await snapshot: DeviceSnapshot in stream {
				guard let self: AdbSession = self else {
					return
				}
				self.snapshot = snapshot
				self.notify()
			}
		}
	}

	private func makeLocator() -> AdbExecutableLocator {
		let bundled: String = Bundle.main.bundleURL.appending(path: "Contents/Helpers/adb").path
		return AdbExecutableLocator(
			overridePath: AppSettings.adbPathOverride,
			environment: ProcessInfo.processInfo.environment,
			homeDirectory: NSHomeDirectory(),
			bundledPath: bundled,
			isExecutable: { (path: String) -> Bool in FileManager.default.isExecutableFile(atPath: path) },
			resolveRealPath: { (path: String) -> String in URL(filePath: path).resolvingSymlinksInPath().path }
		)
	}

	private func notify() {
		for observer: () -> Void in observers {
			observer()
		}
	}
}
