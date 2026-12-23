import Cocoa
import ApplicationServices

final class SantaHatManager {
    private var hatWindows: [String: NSWindow] = [:]
    private var targetFrames: [String: NSRect] = [:]
    private var isEnabled: Bool = true
    private var trackTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    init() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        observers.append(
            wsCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self?.syncHats()
                }
            }
        )
        observers.append(
            wsCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                self?.syncHats()
            }
        )
        observers.append(
            wsCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                self?.syncHats()
            }
        )

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.syncHats()
        }
        RunLoop.main.add(timer, forMode: .common)
        trackTimer = timer
        syncHats()
    }

    deinit {
        trackTimer?.invalidate()
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        removeAllHats()
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled {
            syncHats()
        } else {
            removeAllHats()
        }
    }

    static func hasAccessibilityPermission() -> Bool {
        return AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private func removeAllHats() {
        hatWindows.values.forEach { $0.orderOut(nil) }
        hatWindows.removeAll()
        targetFrames.removeAll()
    }

    func syncHats() {
        guard isEnabled, AXIsProcessTrusted() else {
            removeAllHats()
            return
        }

        let runningApps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.localizedName != nil
        }
        guard !runningApps.isEmpty else {
            removeAllHats()
            return
        }

        let runningNames = Set(runningApps.compactMap { $0.localizedName })
        let dockItems = fetchDockItemFrames()

        let activeKeys = Set(dockItems.keys).intersection(runningNames)
        for key in hatWindows.keys where !activeKeys.contains(key) {
            targetFrames.removeValue(forKey: key)
            if let win = hatWindows.removeValue(forKey: key) {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.22
                    win.animator().alphaValue = 0
                }, completionHandler: {
                    win.orderOut(nil)
                })
            }
        }

        for appName in activeKeys {
            guard let iconFrame = dockItems[appName] else { continue }
            let hatSize = NSSize(width: iconFrame.width * 0.86, height: iconFrame.height * 0.68)
            let hatOrigin = NSPoint(
                x: iconFrame.minX + (iconFrame.width - hatSize.width) / 2,
                y: iconFrame.maxY - hatSize.height * 0.42
            )
            let targetRect = NSRect(origin: hatOrigin, size: hatSize)
            targetFrames[appName] = targetRect

            if let existing = hatWindows[appName] {
                let current = existing.frame
                let smoothed = lerpRect(from: current, to: targetRect, t: 0.28)
                if abs(smoothed.origin.x - current.origin.x) > 0.2 ||
                   abs(smoothed.origin.y - current.origin.y) > 0.2 ||
                   abs(smoothed.width - current.width) > 0.2 ||
                   abs(smoothed.height - current.height) > 0.2 {
                    existing.setFrame(smoothed, display: true)
                }
            } else {
                let win = createHatWindow(frame: targetRect)
                hatWindows[appName] = win
                animateHatIn(win)
            }
        }
    }

    private func lerpRect(from: NSRect, to: NSRect, t: CGFloat) -> NSRect {
        return NSRect(
            x: from.origin.x + (to.origin.x - from.origin.x) * t,
            y: from.origin.y + (to.origin.y - from.origin.y) * t,
            width: from.width + (to.width - from.width) * t,
            height: from.height + (to.height - from.height) * t
        )
    }

    private func createHatWindow(frame: NSRect) -> NSWindow {
        let window = NSWindow(
            contentRect: frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.alphaValue = 0

        let hatView = SantaHatView(frame: NSRect(origin: .zero, size: frame.size))
        hatView.autoresizingMask = [.width, .height]
        window.contentView = hatView
        window.orderFrontRegardless()
        return window
    }

    private func animateHatIn(_ window: NSWindow) {
        guard let contentView = window.contentView else { return }
        contentView.wantsLayer = true
        guard let layer = contentView.layer else { return }

        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.fromValue = 0.25
        spring.toValue = 1.0
        spring.damping = 10
        spring.stiffness = 180
        spring.mass = 0.8
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "popIn")

        // Subtle continuous festive sway so the hat feels alive
        let sway = CABasicAnimation(keyPath: "transform.rotation.z")
        sway.fromValue = -0.045
        sway.toValue = 0.045
        sway.duration = 2.2
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(sway, forKey: "gentleSway")

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 1.0
        }
    }

    private func fetchDockItemFrames() -> [String: NSRect] {
        guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return [:]
        }

        let dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dockElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return [:]
        }

        var result: [String: NSRect] = [:]
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0

        for child in children {
            var roleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXRoleAttribute as CFString, &roleRef)
            if (roleRef as? String) != kAXListRole { continue }

            var listItemsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(child, kAXChildrenAttribute as CFString, &listItemsRef) == .success,
                  let items = listItemsRef as? [AXUIElement] else {
                continue
            }

            for item in items {
                var titleRef: CFTypeRef?
                var posRef: CFTypeRef?
                var sizeRef: CFTypeRef?

                AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleRef)
                AXUIElementCopyAttributeValue(item, kAXPositionAttribute as CFString, &posRef)
                AXUIElementCopyAttributeValue(item, kAXSizeAttribute as CFString, &sizeRef)

                guard let title = titleRef as? String,
                      let posVal = posRef,
                      let sizeVal = sizeRef else {
                    continue
                }

                var point = CGPoint.zero
                var size = CGSize.zero
                if AXValueGetValue(posVal as! AXValue, .cgPoint, &point),
                   AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) {
                    let cocoaY = primaryHeight - point.y - size.height
                    result[title] = NSRect(x: point.x, y: cocoaY, width: size.width, height: size.height)
                }
            }
        }
        return result
    }
}

final class SantaHatView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let w = bounds.width
        let h = bounds.height

        let hatPath = NSBezierPath()
        hatPath.move(to: NSPoint(x: w * 0.14, y: h * 0.24))
        hatPath.curve(
            to: NSPoint(x: w * 0.78, y: h * 0.85),
            controlPoint1: NSPoint(x: w * 0.25, y: h * 0.72),
            controlPoint2: NSPoint(x: w * 0.55, y: h * 0.96)
        )
        hatPath.curve(
            to: NSPoint(x: w * 0.86, y: h * 0.24),
            controlPoint1: NSPoint(x: w * 0.88, y: h * 0.68),
            controlPoint2: NSPoint(x: w * 0.88, y: h * 0.40)
        )
        hatPath.close()

        NSColor(calibratedRed: 0.85, green: 0.10, blue: 0.15, alpha: 1.0).setFill()
        hatPath.fill()

        let brimRect = NSRect(x: w * 0.08, y: h * 0.10, width: w * 0.84, height: h * 0.22)
        let brimPath = NSBezierPath(roundedRect: brimRect, xRadius: h * 0.11, yRadius: h * 0.11)
        NSColor.white.setFill()
        brimPath.fill()

        let pomSize = min(w, h) * 0.24
        let pomRect = NSRect(x: w * 0.74, y: h * 0.74, width: pomSize, height: pomSize)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: pomRect).fill()
    }
}
