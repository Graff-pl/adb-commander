public enum DeviceConnectionState: Sendable, Equatable {
	case noDevice
	case unauthorized(AdbDevice)
	case offline(AdbDevice)
	case ready(AdbDevice)
	case adbConflict(serverProtocolVersion: Int, clientVersion: AdbVersion)
	case error(String)
}

public struct DeviceSnapshot: Sendable, Equatable {
	public let devices: [AdbDevice]
	public let state: DeviceConnectionState

	public init(devices: [AdbDevice], state: DeviceConnectionState) {
		self.devices = devices
		self.state = state
	}
}

public enum DeviceStateMapper {
	public static func state(devices: [AdbDevice], selectedSerial: String?) -> DeviceConnectionState {
		let selected: AdbDevice? = devices.first { (device: AdbDevice) -> Bool in device.serial == selectedSerial } ?? devices.first
		guard let device: AdbDevice = selected else {
			return .noDevice
		}
		switch device.state {
		case .device:
			return .ready(device)
		case .unauthorized:
			return .unauthorized(device)
		case .offline, .other:
			return .offline(device)
		}
	}
}

public struct DeviceMonitor: Sendable {
	private let client: AdbClient
	private let clientVersion: AdbVersion
	private let probe: any AdbServerProbing
	private let interval: Duration

	public init(client: AdbClient, clientVersion: AdbVersion, probe: any AdbServerProbing, interval: Duration = .seconds(2)) {
		self.client = client
		self.clientVersion = clientVersion
		self.probe = probe
		self.interval = interval
	}

	public func snapshots(selectedSerial: @escaping @Sendable () -> String?) -> AsyncStream<DeviceSnapshot> {
		let monitor: DeviceMonitor = self
		return AsyncStream<DeviceSnapshot> { (continuation: AsyncStream<DeviceSnapshot>.Continuation) -> Void in
			let task: Task<Void, Never> = Task {
				var last: DeviceSnapshot?
				while !Task.isCancelled {
					let snapshot: DeviceSnapshot = await monitor.poll(selectedSerial: selectedSerial())
					if snapshot != last {
						continuation.yield(snapshot)
						last = snapshot
					}
					do {
						try await Task.sleep(for: monitor.interval)
					} catch {
						break
					}
				}
				continuation.finish()
			}
			continuation.onTermination = { (_: AsyncStream<DeviceSnapshot>.Continuation.Termination) -> Void in
				task.cancel()
			}
		}
	}

	func poll(selectedSerial: String?) async -> DeviceSnapshot {
		do {
			if let serverVersion: Int = try await probe.serverProtocolVersion(), serverVersion != clientVersion.protocolVersion {
				return DeviceSnapshot(devices: [], state: .adbConflict(serverProtocolVersion: serverVersion, clientVersion: clientVersion))
			}
			let devices: [AdbDevice] = try await client.devices()
			return DeviceSnapshot(devices: devices, state: DeviceStateMapper.state(devices: devices, selectedSerial: selectedSerial))
		} catch {
			return DeviceSnapshot(devices: [], state: .error(String(describing: error)))
		}
	}
}
