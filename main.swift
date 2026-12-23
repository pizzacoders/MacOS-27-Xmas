import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var snowOverlay: DockSnowOverlay!
    private var hatManager: SantaHatManager!

    private var snowEnabled = true
    private var hatsEnabled = true

    private var snowMenuItem: NSMenuItem!
    private var hatsMenuItem: NSMenuItem!
    private var permissionMenuItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        snowOverlay = DockSnowOverlay()
        hatManager = SantaHatManager()

        setupMenuBar()

        if !SantaHatManager.hasAccessibilityPermission() {
            SantaHatManager.requestAccessibilityPermission()
        }
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🎄"

        let menu = NSMenu()

        snowMenuItem = NSMenuItem(title: "Snow on Dock", action: #selector(toggleSnow), keyEquivalent: "s")
        snowMenuItem.state = .on
        menu.addItem(snowMenuItem)

        hatsMenuItem = NSMenuItem(title: "Santa Hats on Open Apps", action: #selector(toggleHats), keyEquivalent: "h")
        hatsMenuItem.state = .on
        menu.addItem(hatsMenuItem)

        menu.addItem(NSMenuItem.separator())

        permissionMenuItem = NSMenuItem(title: "Grant Accessibility Permission...", action: #selector(requestPermission), keyEquivalent: "")
        menu.addItem(permissionMenuItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit MacOS 27 Xmas", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem.menu = menu
        updatePermissionMenuItem()
    }

    private func updatePermissionMenuItem() {
        let granted = SantaHatManager.hasAccessibilityPermission()
        permissionMenuItem.title = granted ? "Accessibility: Granted ✓" : "Grant Accessibility Permission..."
        permissionMenuItem.isEnabled = !granted
    }

    @objc private func toggleSnow() {
        snowEnabled.toggle()
        snowMenuItem.state = snowEnabled ? .on : .off
        snowOverlay.setEnabled(snowEnabled)
    }

    @objc private func toggleHats() {
        hatsEnabled.toggle()
        hatsMenuItem.state = hatsEnabled ? .on : .off
        hatManager.setEnabled(hatsEnabled)
    }

    @objc private func requestPermission() {
        SantaHatManager.requestAccessibilityPermission()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.updatePermissionMenuItem()
            self?.hatManager.syncHats()
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
