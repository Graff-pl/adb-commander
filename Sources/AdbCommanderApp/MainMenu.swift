import AppKit

@MainActor
enum MainMenu {
	static func build(appDelegate: AppDelegate, windowController: MainWindowController) -> NSMenu {
		let mainMenu: NSMenu = NSMenu()
		let appMenu: NSMenu = NSMenu()
		add(String(localized: "About ADB Commander", bundle: .localization), #selector(AppDelegate.showAbout(_:)), "", [], target: appDelegate, to: appMenu)
		add(String(localized: "Acknowledgements", bundle: .localization), #selector(AppDelegate.showAcknowledgements(_:)), "", [], target: appDelegate, to: appMenu)
		appMenu.addItem(.separator())
		add(String(localized: "Settings…", bundle: .localization), #selector(AppDelegate.showSettings(_:)), ",", [.command], target: appDelegate, to: appMenu)
		appMenu.addItem(.separator())
		appMenu.addItem(withTitle: String(localized: "Hide ADB Commander", bundle: .localization), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
		appMenu.addItem(.separator())
		appMenu.addItem(withTitle: String(localized: "Quit ADB Commander", bundle: .localization), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		addSubmenu(appMenu, title: "ADB Commander", to: mainMenu)

		let fileMenu: NSMenu = NSMenu(title: String(localized: "File", bundle: .localization))
		add(String(localized: "Open", bundle: .localization), #selector(MainWindowController.openItems(_:)), "o", [.command], target: windowController, to: fileMenu)
		add(String(localized: "View (F3)", bundle: .localization), #selector(MainWindowController.viewItems(_:)), "y", [.command], target: windowController, to: fileMenu)
		add(String(localized: "Edit (F4)", bundle: .localization), #selector(MainWindowController.editItems(_:)), "", [], target: windowController, to: fileMenu)
		fileMenu.addItem(.separator())
		add(String(localized: "Copy (F5)", bundle: .localization), #selector(MainWindowController.copyItems(_:)), "c", [.command, .shift], target: windowController, to: fileMenu)
		add(String(localized: "Move (F6)", bundle: .localization), #selector(MainWindowController.moveItems(_:)), "m", [.command, .shift], target: windowController, to: fileMenu)
		add(String(localized: "New Folder (F7)", bundle: .localization), #selector(MainWindowController.newFolder(_:)), "n", [.command, .shift], target: windowController, to: fileMenu)
		add(String(localized: "Delete (F8)", bundle: .localization), #selector(MainWindowController.deleteItems(_:)), "\u{8}", [.command], target: windowController, to: fileMenu)
		add(String(localized: "Rename (⇧F6)", bundle: .localization), #selector(MainWindowController.renameItem(_:)), "", [], target: windowController, to: fileMenu)
		fileMenu.addItem(.separator())
		fileMenu.addItem(withTitle: String(localized: "Close Window", bundle: .localization), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
		addSubmenu(fileMenu, title: String(localized: "File", bundle: .localization), to: mainMenu)

		let editMenu: NSMenu = NSMenu(title: String(localized: "Edit", bundle: .localization))
		editMenu.addItem(withTitle: String(localized: "Cut", bundle: .localization), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
		editMenu.addItem(withTitle: String(localized: "Copy", bundle: .localization), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
		editMenu.addItem(withTitle: String(localized: "Paste", bundle: .localization), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
		editMenu.addItem(withTitle: String(localized: "Select All", bundle: .localization), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
		addSubmenu(editMenu, title: String(localized: "Edit", bundle: .localization), to: mainMenu)

		let viewMenu: NSMenu = NSMenu(title: String(localized: "View", bundle: .localization))
		add(String(localized: "Refresh", bundle: .localization), #selector(MainWindowController.refresh(_:)), "r", [.command], target: windowController, to: viewMenu)
		add(String(localized: "Show Hidden Files", bundle: .localization), #selector(MainWindowController.toggleHiddenFiles(_:)), ".", [.command, .shift], target: windowController, to: viewMenu)
		add(String(localized: "Go to Folder…", bundle: .localization), #selector(MainWindowController.goToFolder(_:)), "g", [.command, .shift], target: windowController, to: viewMenu)
		addSubmenu(viewMenu, title: String(localized: "View", bundle: .localization), to: mainMenu)

		let windowMenu: NSMenu = NSMenu(title: String(localized: "Window", bundle: .localization))
		windowMenu.addItem(withTitle: String(localized: "Minimize", bundle: .localization), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
		addSubmenu(windowMenu, title: String(localized: "Window", bundle: .localization), to: mainMenu)
		NSApplication.shared.windowsMenu = windowMenu
		return mainMenu
	}

	static func add(_ title: String, _ action: Selector, _ key: String, _ modifiers: NSEvent.ModifierFlags, target: AnyObject?, to menu: NSMenu) {
		let item: NSMenuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
		item.keyEquivalentModifierMask = modifiers
		item.target = target
		menu.addItem(item)
	}

	static func addSubmenu(_ submenu: NSMenu, title: String, to menu: NSMenu) {
		let item: NSMenuItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
		item.submenu = submenu
		menu.addItem(item)
	}
}
