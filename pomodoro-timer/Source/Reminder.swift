import AppKit
import SwiftUI

enum ReminderPlacement {
    static let size = CGSize(width: 318, height: 97)

    static func screenIndex(for pointer: CGPoint, frames: [CGRect]) -> Int? {
        frames.firstIndex { $0.contains(pointer) }
    }

    static func frame(in visible: CGRect) -> CGRect {
        let gap = min(14, visible.width / 12, visible.height / 12)
        let width = min(size.width, visible.width - gap * 2)
        let height = min(size.height, visible.height - gap * 2)
        return CGRect(x: visible.maxX - gap - width, y: visible.maxY - gap - height,
                      width: width, height: height)
    }
}

final class ReminderPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class ReminderHost: NSHostingView<ReminderView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class Reminder {
    private(set) var panel: ReminderPanel?
    private var timeout: Timer?
    private var displayID: NSNumber?
    private static let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")

    func show(view: ReminderView) {
        hide()
        let screens = NSScreen.screens
        let index = ReminderPlacement.screenIndex(for: NSEvent.mouseLocation, frames: screens.map(\.frame))
        guard let screen = index.map({ screens[$0] }) ?? NSScreen.main ?? screens.first else { return }
        displayID = screen.deviceDescription[Self.screenNumber] as? NSNumber
        let rect = ReminderPlacement.frame(in: screen.visibleFrame)
        let panel = ReminderPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.title = "Pomodoro Timer reminder"
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        let host = ReminderHost(rootView: view)
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(rect, display: true)
        self.panel = panel
        panel.orderFrontRegardless()
        let timeout = Timer(timeInterval: 12, repeats: false) { [weak self] _ in self?.hide() }
        RunLoop.main.add(timeout, forMode: .common)
        self.timeout = timeout
    }

    func reposition() {
        guard let panel else { return }
        let screens = NSScreen.screens
        let original = screens.first { ($0.deviceDescription[Self.screenNumber] as? NSNumber) == displayID }
        let index = ReminderPlacement.screenIndex(for: NSEvent.mouseLocation, frames: screens.map(\.frame))
        guard let screen = original ?? index.map({ screens[$0] }) ?? screens.first else { hide(); return }
        displayID = screen.deviceDescription[Self.screenNumber] as? NSNumber
        panel.setFrame(ReminderPlacement.frame(in: screen.visibleFrame), display: true)
    }

    func hide() {
        timeout?.invalidate()
        timeout = nil
        panel?.orderOut(nil)
        panel = nil
        displayID = nil
    }
}
