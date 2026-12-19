import AppKit

@MainActor
enum MainMenu {
	static func build(appDelegate: AppDelegate, windowController: MainWindowController) -> NSMenu {
		let mainMenu: NSMenu = NSMenu()
		let appMenu: NSMenu = NSMenu()
		appMenu.addItem(withTitle: String(localized: "About ADB Commander"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
		appMenu.addItem(.separator())
		appMenu.addItem(withTitle: String(localized: "Hide ADB Commander"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
		appMenu.addItem(.separator())
		appMenu.addItem(withTitle: String(localized: "Quit ADB Commander"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		addSubmenu(appMenu, title: "ADB Commander", to: mainMenu)

		let editMenu: NSMenu = NSMenu(title: String(localized: "Edit"))
		editMenu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
		editMenu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
		editMenu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
		editMenu.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
		addSubmenu(editMenu, title: String(localized: "Edit"), to: mainMenu)

		let viewMenu: NSMenu = NSMenu(title: String(localized: "View"))
		add(String(localized: "Refresh"), #selector(MainWindowController.refresh(_:)), "r", [.command], target: windowController, to: viewMenu)
		add(String(localized: "Show Hidden Files"), #selector(MainWindowController.toggleHiddenFiles(_:)), ".", [.command, .shift], target: windowController, to: viewMenu)
		add(String(localized: "Go to Folder…"), #selector(MainWindowController.goToFolder(_:)), "g", [.command, .shift], target: windowController, to: viewMenu)
		addSubmenu(viewMenu, title: String(localized: "View"), to: mainMenu)

		let windowMenu: NSMenu = NSMenu(title: String(localized: "Window"))
		windowMenu.addItem(withTitle: String(localized: "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
		addSubmenu(windowMenu, title: String(localized: "Window"), to: mainMenu)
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
