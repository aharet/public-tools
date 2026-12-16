import AppKit
import SwiftUI

final class Application: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let clock = FocusClock()
    private let reminder = Reminder()
    private let popover = NSPopover()
    private var item: NSStatusItem!
    private var controlsWindow: NSWindow?
    private var editingSettings = false
    private var showsMenuIcon: Bool {
        UserDefaults.standard.object(forKey: "showMenuIcon") as? Bool ?? true
    }
    private var playingSound: NSSound?
    private var bellPending = false
    private var screensAsleep = false
    private var sessionInactive = false
    private var pendingReminder = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: 28)
        item.isVisible = showsMenuIcon
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self
        popover.animates = false
        clock.onChange = { [weak self] previous, phase in self?.changed(from: previous, to: phase) }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(workspaceEvent(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceEvent(_:)), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceEvent(_:)), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceEvent(_:)), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceEvent(_:)), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clockChanged),
            name: .NSSystemClockDidChange, object: nil)
        updateIcon()
        clock.reconcile()
        let needsWindow = !showsMenuIcon && !pendingReminder && reminder.panel == nil
        if clock.phase == .idle || needsWindow {
            DispatchQueue.main.async { [weak self] in self?.openControls() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if item != nil { openControls() }
        return true
    }

    func windowDidResignKey(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === controlsWindow,
           !editingSettings, clock.phase.isActive {
            closeControls()
        }
    }

    @objc private func workspaceEvent(_ note: Notification) {
        switch note.name {
        case NSWorkspace.screensDidSleepNotification: screensAsleep = true
        case NSWorkspace.screensDidWakeNotification: screensAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionInactive = false
        default: break
        }
        if screensAsleep || sessionInactive {
            if reminder.panel != nil, case .finished = clock.phase { pendingReminder = true }
            reminder.hide()
        }
        clock.reconcile()
        deliverIfReady()
    }

    @objc private func screensChanged() {
        reminder.reposition()
        deliverIfReady()
    }

    @objc private func clockChanged() { clock.reconcile() }

    @objc private func menuClick() {
        if popover.isShown { popover.performClose(nil); return }
        openControls()
    }

    private func openControls() {
        guard !popover.isShown else { return }
        if let window = controlsWindow, window.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        reminder.hide()
        editingSettings = false
        let view = ControlsView(clock: clock,
            start: { [weak self] kind, minutes in self?.clock.start(kind, minutes: minutes) },
            cancel: { [weak self] in
                self?.clock.clear()
                DispatchQueue.main.async { [weak self] in self?.openControls() }
            },
            preview: { [weak self] sound in self?.preview(sound) },
            listen: { [weak self] sound in self?.play(sound) },
            quit: { [weak self] in self?.clock.clear(); NSApp.terminate(nil) },
            showsMenuIcon: showsMenuIcon,
            setIconVisibility: { [weak self] visible in self?.setIconVisibility(visible) },
            settingsChanged: { [weak self] editing in
                guard let self else { return }
                self.editingSettings = editing
                let size = editing ? ControlsView.settingsSize : ControlsView.timerSize(for: self.clock.phase)
                if self.popover.isShown { self.popover.contentSize = size }
                self.controlsWindow?.setContentSize(size)
            })
        let controller = NSHostingController(rootView: view)
        guard item.isVisible, let button = item.button, button.window != nil else {
            let window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable]
            window.title = "Pomodoro Timer"
            window.appearance = NSAppearance(named: .darkAqua)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            controlsWindow = window
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        popover.contentViewController = controller
        popover.contentSize = ControlsView.timerSize(for: clock.phase)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closeControls() {
        popover.performClose(nil)
        let window = controlsWindow
        controlsWindow = nil
        window?.orderOut(nil)
    }

    private func setIconVisibility(_ visible: Bool) {
        guard visible != showsMenuIcon else { return }
        UserDefaults.standard.set(visible, forKey: "showMenuIcon")
        closeControls()
        item.isVisible = visible
        updateIcon()
        DispatchQueue.main.async { [weak self] in self?.openControls() }
    }

    func popoverDidClose(_ notification: Notification) {
        if !popover.isShown { popover.contentViewController = nil }
        updateIcon()
    }

    private func changed(from previous: Phase, to phase: Phase) {
        reminder.hide()
        if !(previous.isActive && phase.isActive) { closeControls() }
        updateIcon()
        if case .finished = phase { pendingReminder = true } else { pendingReminder = false }
        bellPending = pendingReminder
        deliverIfReady()
    }

    private func updateIcon() {
        let symbol: String
        let hint: String
        switch clock.phase {
        case .idle:
            symbol = "Ready"
            hint = "Pomodoro Timer: click to choose a duration."
        case let .running(session):
            symbol = "Running"
            hint = session.kind == .focus ? "Focusing. Click for timer controls." : "On a break. Click for timer controls."
        case .paused:
            symbol = "Ready"
            hint = "Timer paused. Click for timer controls."
        case .finished:
            symbol = "Done"
            hint = "Timer complete. Click to choose your next session."
        }
        if let button = item.button {
            button.target = self
            button.action = #selector(menuClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            let image = NSImage(named: symbol)
            image?.size = NSSize(width: 18, height: 18)
            image?.isTemplate = true
            button.imageScaling = .scaleNone
            button.image = image
            button.toolTip = hint
            button.setAccessibilityLabel(hint)
        }
    }

    private func deliverIfReady() {
        guard pendingReminder, !screensAsleep, !sessionInactive, !NSScreen.screens.isEmpty,
              case let .finished(session) = clock.phase else { return }
        pendingReminder = false
        if bellPending { play(.saved); bellPending = false }
        reminder.show(view: ReminderView(session: session, defaultMinutes: clock.defaultMinutes, isPreview: false,
            start: { [weak self] kind, minutes in
                guard let self, self.clock.phase == .finished(session) else { return }
                self.clock.start(kind, minutes: minutes)
            }, dismiss: { [weak self] in self?.clock.clear() }))
    }

    private func play(_ choice: TimerSound) {
        playingSound?.stop()
        playingSound = nil
        guard choice != .silent, let url = Bundle.main.url(forResource: choice.rawValue, withExtension: "wav") else { return }
        playingSound = NSSound(contentsOf: url, byReference: false)
        playingSound?.play()
    }

    private func preview(_ draft: TimerSound?) {
        if draft == nil { closeControls() }
        play(draft ?? .saved)
        let sample = Session(kind: .focus, minutes: clock.defaultMinutes, end: Date())
        reminder.show(view: ReminderView(session: sample, defaultMinutes: clock.defaultMinutes,
            isPreview: true, start: { [weak self] _, _ in self?.reminder.hide() },
            dismiss: { [weak self] in self?.reminder.hide() }))
    }
}
