# ADB Commander

A two-panel file manager for macOS that copies files between your Mac and an Android phone over a USB cable. It is built in the style of Midnight Commander, with a native macOS interface.

- **Left panel:** files on your Mac.
- **Right panel:** the whole file tree of the phone, from `/` down. This is the same view as Device Explorer in Android Studio.
- **Operations:** view, edit, copy, move, delete, new folder and rename. You can run them with drag and drop, the button bar, the function keys F3-F8 or the menu shortcuts.
- **Files on the phone open directly.** The app downloads a copy, opens it in a Mac app and sends every saved change back to the phone.
- **adb is included.** You do not need to install Android Studio or the Android SDK.

![ADB Commander: Mac files in the left panel, the phone file tree in the right panel](docs/screenshots/ADB-Commander-EN.png)

**[Download the latest version (DMG)](https://github.com/kkniekrasz/adb-commander/releases/latest)**

Polish version: [README.pl.md](README.pl.md).

## Requirements

- macOS 14 Sonoma or newer, on Apple silicon or Intel.
- An Android phone with **USB debugging** enabled, and a USB data cable. A charge-only cable does not work.

## Installation

1. Download `ADB-Commander-<version>.dmg` from the [latest release](https://github.com/kkniekrasz/adb-commander/releases/latest). The file is in the **Assets** list at the bottom of the release.
2. Open the downloaded file.
3. Drag **ADB Commander** onto the **Applications** folder.
4. Eject the disk image.

### First launch: the app is not notarized

The app is signed ad hoc, not with an Apple Developer ID. When you open a copy downloaded from the internet for the first time, macOS blocks it with the message *"ADB Commander" cannot be opened*. You can allow it in either of two ways:

- **System Settings:** try to open the app once. Then go to **System Settings → Privacy & Security**, scroll down to the message about ADB Commander and click **Open Anyway**. Confirm with your password.
- **Terminal:** remove the quarantine attribute, then open the app as usual:

  ```sh
  xattr -dr com.apple.quarantine "/Applications/ADB Commander.app"
  ```

You only need to do this once per installed version.

## Preparing the phone

1. On the phone, open **Settings → About phone** and tap **Build number** seven times. This unlocks **Developer options**. On some phones the build number is under **Software information**.
2. Open **Settings → System → Developer options** and turn on **USB debugging**.
3. Connect the phone to the Mac and unlock the screen.
4. Accept the **Allow USB debugging?** prompt. Tick **Always allow from this computer** so it does not ask again.

The phone panel shows what to do next as long as the phone is missing, has not authorized this Mac, or is offline. A phone that was authorized earlier stays usable while its screen is locked.

## Using the app

The active panel has a blue frame. **Tab** switches between panels. Clicking a panel also makes it active.

**Navigating the tree:**
- Click the disclosure triangle, double-click a folder, or press → / ← to expand or collapse it.
- **Go to Folder** (⇧⌘G) jumps to a typed path, for example `/sdcard/DCIM` on the phone or `~/Downloads` on the Mac.
- On the Mac side, the popup at the top changes the root folder of the tree. **Choose Root Folder…** picks any folder. The default root is your home folder.
- When the phone connects, the phone panel opens `/sdcard`. This is the shared storage folder with DCIM, Download, Pictures and similar folders.

**Where copied files go:** the target is the folder selected in the *other* panel. If a file is selected there, its parent folder is used. If nothing is selected on the phone side, the target is `/sdcard`.

### Keyboard shortcuts

| Action | Function key | Menu shortcut |
|---|---|---|
| Open in the default app (folder: expand or collapse) | Return | ⌘O, ⌘↓ |
| View with Quick Look | F3 | ⌘Y |
| Edit in the default text editor | F4 | |
| Copy to the other panel | F5 | ⇧⌘C |
| Move to the other panel | F6 | ⇧⌘M |
| New folder | F7 | ⇧⌘N |
| Delete | F8 | ⌘⌫ |
| Rename | ⇧F6 | |
| Switch panel | Tab | |
| Refresh | | ⌘R |
| Show hidden files | | ⇧⌘. |
| Go to Folder | | ⇧⌘G |
| Settings | | ⌘, |

On a MacBook keyboard the F-keys may control brightness and volume instead. Hold **fn**, or turn on **System Settings → Keyboard → Keyboard Shortcuts → Function Keys → Use F1, F2, etc. keys as standard function keys**.

### Opening and editing files

**Return** or a double-click opens the selected file in its default app, the same as `open` in Terminal. **F4** opens it in the default text editor. **F3** shows it in Quick Look. On a folder, Return expands or collapses it.

A file on the phone cannot be opened in place, so the app first downloads a copy to `~/Library/Caches/pl.graff.ADBCommander/RemoteFiles/`. Large files take as long as a copy, and the progress window has a Cancel button. While the app is running it checks the copy every second. About two seconds after you save it, the app sends it back to the phone and shows "Sent to the phone" in the button bar.

- If the file on the phone changed or was deleted after you opened it, the app asks before replacing it: **Send to Phone** or **Don’t Send**.
- If sending fails, for example because the cable was disconnected, the app shows an error. Save the file again to retry.
- Changes saved after you quit ADB Commander are not sent. The app deletes the copies when it quits.

### Language

The app is available in English and Polish. By default it follows the macOS language. To choose a language, open **Settings** (⌘,) and pick it in **Language**. The app restarts with the new language. If an operation is running, the app asks first, because restarting stops it.

### Drag and drop

- Drag items from one panel to the other to copy them. Hold **⌘** while dropping to move them instead.
- If you drop onto a folder, the items go into that folder. If you drop onto a file, they go into that file's folder.
- You can drag files from Finder onto the phone panel.
- You can drag files from the Mac panel to Finder and to other apps. Dragging from the phone panel to Finder is not supported.

### Copy and move

- Before an operation starts, the app asks you to confirm it and shows the target folder.
- A progress sheet then shows the current file, the file count and the amount of data. **Cancel** stops the operation and removes the partly copied file.
- If an item already exists at the target, the app asks what to do: **Replace**, **Skip**, **Replace All**, **Skip All** or **Cancel**.
- **Move** checks the size of every copied file. It deletes the source only after the whole item has been copied.
- When the operation ends with errors, skipped items or a cancellation, a report lists each affected path with the reason.

### Delete

- **On the phone, deletion is permanent.** There is no trash on the phone. The app asks for confirmation first.
- On the Mac, deleted items go to the Trash.

### Known limitations

- Symbolic links inside a copied folder are skipped and reported. They are not followed. A link that you select directly and that points to a folder is copied as that folder.
- Android does not accept file names that contain a line break. Such files are reported as "Permission denied".
- Every file is a separate `adb push`/`adb pull` call. Many small files therefore copy at roughly 5-8 files per second. Large files transfer at the speed of the USB link.
- Folders that Android protects, for example `/data` or other apps' folders under `/sdcard/Android/data`, show a lock icon and cannot be opened without root.

## Which adb is used

ADB Commander checks these locations in this order:

1. The path set in **Settings** (⌘,). A change takes effect after you restart the app.
2. `$ANDROID_HOME/platform-tools/adb` or `$ANDROID_SDK_ROOT/platform-tools/adb`. An app started from Finder or the Dock does not see variables set in your shell profile, so these only apply when you start the app from Terminal (`open -a "ADB Commander"`).
3. `~/Library/Android/sdk/platform-tools/adb`, the location Android Studio uses.
4. `/opt/homebrew/bin/adb` and `/usr/local/bin/adb` (Homebrew).
5. The adb built into the app (`ADB Commander.app/Contents/Helpers/adb`).

If an adb server is already running, the app uses the first adb in this list whose protocol version matches that server. Otherwise it uses the first adb in the list that runs. The app therefore prefers an adb that is already installed. This way it shares the adb server with Android Studio, scrcpy and the `adb` command line.

**Version conflict.** Only one adb server can run at a time. If a server of a different, incompatible version is already running, for example one started by an old SDK, the phone panel says so and lists the adb copies that were found. The app never stops that server on its own. You can:

- click **Choose adb…** and select an adb that matches the running server, or
- click **Restart adb server…**. This stops the running server, so other tools using it lose their connection, and starts a new one with the first adb from the list above. If a transfer is running when another tool replaces the server, the transfer stops with a message instead of fighting over the server.

## Android File Transfer, Image Capture and adb

The phone's USB connection can be used by only one program at a time:

- While any adb server is connected to the phone, **Android File Transfer cannot connect**. Run `adb kill-server` if you want to use Android File Transfer again.
- When the phone is in "File transfer" (MTP) mode, the macOS process `ptpcamerad` (Image Capture) may take over the MTP interface. ADB Commander uses adb, not MTP, so this does not affect it.

## Building from source

Requirements: Xcode 26 or newer (Swift 6.2 or newer). The build machine and the built app both need macOS 14 or newer.

```sh
git clone <repository-url> adb-commander
cd adb-commander
scripts/fetch-adb.sh      # downloads Platform-Tools 37.0.0, verifies SHA-256, extracts adb into vendor/adb/
scripts/build-app.sh      # universal release build -> build/ADB Commander.app
scripts/make-dmg.sh       # disk image -> dist/ADB-Commander-<version>.dmg (sets the window layout through Finder; macOS asks once for permission to control Finder)
scripts/make-icon.sh      # regenerates Resources/AppIcon.svg and AppIcon.icns (needs rsvg-convert)
scripts/make-dmg-background.sh  # regenerates Resources/dmg-background.svg and .tiff (needs rsvg-convert)
```

To open the project in Xcode, run `xed .` in the project folder and pick the **ADBCommander** scheme. A build run from Xcode has no bundled adb, so it uses the adb from the Android SDK.

### Tests

```sh
swift test                                              # unit tests; the phone tests are skipped
ADB_COMMANDER_TEST_SERIAL=<serial> swift test --filter AdbCommanderIntegrationTests
ADB_COMMANDER_TEST_SERIAL=<serial> ADB_COMMANDER_TEST_LARGE=1 swift test --filter AdbCommanderIntegrationTests
```

- `<serial>` is the first column of `adb devices`.
- The integration tests write only to `/sdcard/adb-commander-test/` on the phone. A sandbox guard rejects any write outside that folder.
- `ADB_COMMANDER_TEST_LARGE=1` adds a test with a file larger than 2 GB, which needs about 2.5 GB of free space on the phone and on the Mac.

## License

ADB Commander is released under the Apache License 2.0. See [LICENSE](LICENSE).

The bundled `adb` comes from Android SDK Platform-Tools and is licensed under the Apache License 2.0. Its NOTICE file is included in the app; you can read it under **ADB Commander → Acknowledgements**.
