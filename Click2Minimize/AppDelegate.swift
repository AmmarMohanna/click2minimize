import Cocoa
import ApplicationServices
import ServiceManagement

class AppDelegate: NSObject, NSApplicationDelegate {
    
    private var statusItem: NSStatusItem!
    private var globalMonitor: Any?
    
    private var isEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "Click2MinimizeEnabled")
            updateStatusItemIcon()
            updateMenu()
        }
    }
    
    private var launchAtLogin: Bool {
        get { UserDefaults.standard.bool(forKey: "LaunchAtLogin") }
        set { UserDefaults.standard.set(newValue, forKey: "LaunchAtLogin") }
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        
        setupStatusItem()
        isEnabled = UserDefaults.standard.object(forKey: "Click2MinimizeEnabled") as? Bool ?? true
        
        checkAccessibilityPermissions()
        setupGlobalMonitor()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
    
    // MARK: - Global Mouse Click Monitoring
    
    private func setupGlobalMonitor() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            self?.handleDockClick(at: NSEvent.mouseLocation)
        }
    }
    
    private func handleDockClick(at screenLocation: NSPoint) {
        guard isEnabled else { return }
        guard isClickInDockArea(at: screenLocation) else { return }
        guard let currentApp = NSWorkspace.shared.frontmostApplication else { return }
        
        let visibleWindowCount = countVisibleWindows(for: currentApp)
        let totalWindowCount = countAllWindows(for: currentApp)
        
        // After a short delay, check if the same app is still frontmost
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self = self, self.isEnabled else { return }
            
            let newFrontApp = NSWorkspace.shared.frontmostApplication
            
            // If the same app is still frontmost
            if let new = newFrontApp,
               currentApp.processIdentifier == new.processIdentifier ||
               currentApp.bundleIdentifier == new.bundleIdentifier {
                
                if visibleWindowCount > 0 {
                    self.minimizeAllWindows(for: currentApp)
                } else if totalWindowCount > 0 {
                    self.restoreAllWindows(for: currentApp)
                }
            }
        }
    }
    
    private func isClickInDockArea(at point: NSPoint) -> Bool {
        guard let screen = NSScreen.main else { return false }
        let dockHeight: CGFloat = 90
        let dockPosition = getDockPosition()
        
        switch dockPosition {
        case "bottom":
            return point.y < dockHeight
        case "left":
            return point.x < dockHeight
        case "right":
            return point.x > (screen.frame.width - dockHeight)
        default:
            return point.y < dockHeight
        }
    }
    
    private func getDockPosition() -> String {
        if let plist = UserDefaults.standard.persistentDomain(forName: "com.apple.dock"),
           let orientation = plist["orientation"] as? String {
            return orientation
        }
        return "bottom"
    }
    
    // MARK: - PID Resolution
    
    private func getValidPID(for app: NSRunningApplication) -> pid_t {
        if app.processIdentifier > 0 {
            return app.processIdentifier
        }
        
        // Try bundle identifier lookup
        if let bundleId = app.bundleIdentifier,
           let runningApp = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first,
           runningApp.processIdentifier > 0 {
            return runningApp.processIdentifier
        }
        
        // Fallback: Use pgrep for apps like Calendar that return invalid PIDs
        if let appName = app.localizedName {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
            process.arguments = ["-x", appName]
            
            let pipe = Pipe()
            process.standardOutput = pipe
            
            do {
                try process.run()
                process.waitUntilExit()
                
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   let pid = Int32(output.components(separatedBy: "\n").first ?? "") {
                    return pid
                }
            } catch {}
        }
        
        return -1
    }
    
    // MARK: - Window Counting
    
    private func countVisibleWindows(for app: NSRunningApplication) -> Int {
        var pid = app.processIdentifier
        if pid <= 0 { pid = getValidPID(for: app) }
        guard pid > 0 else { return 0 }
        
        let appElement = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement], !windows.isEmpty {
            var count = 0
            for window in windows {
                var minimizedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success {
                    if let minimized = minimizedRef as? Bool, !minimized {
                        count += 1
                    }
                } else {
                    count += 1
                }
            }
            return count
        }
        
        return countVisibleWindowsViaCGWindowList(for: pid)
    }
    
    private func countVisibleWindowsViaCGWindowList(for pid: pid_t) -> Int {
        let options = CGWindowListOption(arrayLiteral: .excludeDesktopElements)
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return 0
        }
        
        var count = 0
        for window in windowList {
            if let windowPID = window[kCGWindowOwnerPID as String] as? pid_t,
               windowPID == pid,
               let layer = window[kCGWindowLayer as String] as? Int,
               layer == 0,
               let onScreen = window[kCGWindowIsOnscreen as String] as? Bool,
               onScreen == true {
                count += 1
            }
        }
        return count
    }
    
    private func countAllWindows(for app: NSRunningApplication) -> Int {
        var pid = app.processIdentifier
        if pid <= 0 { pid = getValidPID(for: app) }
        guard pid > 0 else { return 0 }
        
        let appElement = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement], !windows.isEmpty {
            return windows.count
        }
        
        return countAllWindowsViaCGWindowList(for: pid)
    }
    
    private func countAllWindowsViaCGWindowList(for pid: pid_t) -> Int {
        let options = CGWindowListOption(arrayLiteral: .excludeDesktopElements)
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return 0
        }
        
        var count = 0
        for window in windowList {
            if let windowPID = window[kCGWindowOwnerPID as String] as? pid_t,
               windowPID == pid,
               let layer = window[kCGWindowLayer as String] as? Int,
               layer == 0 {
                count += 1
            }
        }
        return count
    }
    
    // MARK: - Window Management
    
    private func minimizeAllWindows(for app: NSRunningApplication) {
        var pid = app.processIdentifier
        if pid <= 0 { pid = getValidPID(for: app) }
        
        guard pid > 0 else {
            _ = minimizeViaAppleScript(appName: app.localizedName ?? "")
            return
        }
        
        let appElement = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        var didMinimize = false
        
        if result == .success, let windows = windowsRef as? [AXUIElement], !windows.isEmpty {
            for window in windows {
                var minimizedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success {
                    if let minimized = minimizedRef as? Bool, minimized {
                        continue
                    }
                }
                
                if AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, true as CFTypeRef) == .success {
                    didMinimize = true
                }
            }
        } else {
            didMinimize = minimizeViaAppleScript(appName: app.localizedName ?? "")
        }
        
        if didMinimize {
            NSSound(named: "Pop")?.play()
        }
    }
    
    private func restoreAllWindows(for app: NSRunningApplication) {
        var pid = app.processIdentifier
        if pid <= 0 { pid = getValidPID(for: app) }
        
        guard pid > 0 else {
            _ = restoreViaAppleScript(appName: app.localizedName ?? "")
            return
        }
        
        let appElement = AXUIElementCreateApplication(pid)
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        if result == .success, let windows = windowsRef as? [AXUIElement], !windows.isEmpty {
            for window in windows {
                var minimizedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef) == .success {
                    if let minimized = minimizedRef as? Bool, minimized {
                        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, false as CFTypeRef)
                    }
                }
            }
        } else {
            _ = restoreViaAppleScript(appName: app.localizedName ?? "")
        }
    }
    
    private func minimizeViaAppleScript(appName: String) -> Bool {
        let script = """
        tell application "System Events"
            tell process "\(appName)"
                set windowCount to count of windows
                repeat with i from 1 to windowCount
                    try
                        set value of attribute "AXMinimized" of window i to true
                    end try
                end repeat
            end tell
        end tell
        """
        
        var error: NSDictionary?
        if let scriptObject = NSAppleScript(source: script) {
            scriptObject.executeAndReturnError(&error)
            return error == nil
        }
        return false
    }
    
    private func restoreViaAppleScript(appName: String) -> Bool {
        let script = """
        tell application "System Events"
            tell process "\(appName)"
                set windowCount to count of windows
                repeat with i from 1 to windowCount
                    try
                        set value of attribute "AXMinimized" of window i to false
                    end try
                end repeat
            end tell
        end tell
        """
        
        var error: NSDictionary?
        if let scriptObject = NSAppleScript(source: script) {
            scriptObject.executeAndReturnError(&error)
            return error == nil
        }
        return false
    }
    
    // MARK: - Accessibility Permissions
    
    private func checkAccessibilityPermissions() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        if !accessEnabled {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.showAccessibilityAlert()
            }
        }
    }
    
    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = "Click2Minimize needs accessibility permissions to detect Dock clicks and minimize windows. Please grant access in System Settings > Privacy & Security > Accessibility."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")
        
        NSApp.activate(ignoringOtherApps: true)
        
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
    
    // MARK: - Status Bar
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem.button {
            button.title = "▼"
            button.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        }
        
        updateStatusItemIcon()
        updateMenu()
    }
    
    private func updateMenu() {
        guard let statusItem = statusItem else { return }
        let menu = NSMenu()
        
        let titleItem = NSMenuItem(title: "Click2Minimize", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let enableItem = NSMenuItem(title: isEnabled ? "✓ Enabled" : "Disabled", action: #selector(toggleEnabled), keyEquivalent: "e")
        menu.addItem(enableItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let launchItem = NSMenuItem(title: launchAtLogin ? "✓ Launch at Login" : "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        menu.addItem(launchItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let permItem = NSMenuItem(title: "Check Permissions...", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        menu.addItem(permItem)
        
        menu.addItem(NSMenuItem.separator())
        
        menu.addItem(NSMenuItem(title: "About", action: #selector(showAbout), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Quit Click2Minimize", action: #selector(quit), keyEquivalent: "q"))
        
        statusItem.menu = menu
    }
    
    private func updateStatusItemIcon() {
        guard let statusItem = statusItem, let button = statusItem.button else { return }
        button.title = isEnabled ? "▼" : "▽"
        button.toolTip = isEnabled ? "Click2Minimize: Active" : "Click2Minimize: Disabled"
    }
    
    // MARK: - Menu Actions
    
    @objc private func toggleEnabled(_ sender: NSMenuItem) {
        isEnabled.toggle()
    }
    
    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        launchAtLogin.toggle()
        updateMenu()
        
        if #available(macOS 13.0, *) {
            do {
                if launchAtLogin {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {}
        }
    }
    
    @objc private func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    
    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Click2Minimize"
        alert.informativeText = """
        Version 1.0
        
        Minimize apps instantly by clicking their Dock icon.
        Restores the familiar window behavior found in Windows and Linux.
        
        Created by Ammar Mohanna
        github.com/AmmarMohanna/Click2Minimize
        
        © 2026 Ammar Mohanna. MIT License.
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")
        
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
    
    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}

// App entry point
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
