// swift-tools-version: 6.0
import PackageDescription

let package: Package = Package(
	name: "ADBCommander",
	platforms: [
		.macOS(.v14),
	],
	products: [
		.executable(name: "ADBCommander", targets: ["AdbCommanderApp"]),
	],
	targets: [
		.target(name: "AdbCommanderCore"),
		.executableTarget(
			name: "AdbCommanderApp",
			dependencies: ["AdbCommanderCore"]
		),
		.testTarget(
			name: "AdbCommanderCoreTests",
			dependencies: ["AdbCommanderCore"],
			resources: [.copy("Fixtures")]
		),
		.testTarget(
			name: "AdbCommanderIntegrationTests",
			dependencies: ["AdbCommanderCore"]
		),
	]
)
