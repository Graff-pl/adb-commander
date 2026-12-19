public enum TargetResolver {
	public static let defaultDeviceDirectory: String = "/sdcard"

	public static func targetDirectory(selected: FileItem?, side: PanelSide, panelRootPath: String) -> String {
		guard let selected: FileItem = selected else {
			switch side {
			case .device:
				return defaultDeviceDirectory
			case .local:
				return panelRootPath
			}
		}
		if selected.isDirectoryLike {
			return selected.path
		}
		return RemotePath.parent(selected.path)
	}
}
