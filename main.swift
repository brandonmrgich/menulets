// ---
// label: menubar-caffeinate app
// role: Single-file AppKit menu bar app that keeps the Mac awake by owning a
//   /usr/bin/caffeinate child process. No Dock icon (LSUIElement).
// invariants:
//   - reconcile() is the only place that starts or stops caffeinate. Every
//     state change (menu action, power change, tick) calls it.
//   - caffeinate runs iff session is .on, not expired, and not paused by the
//     "Only When Plugged In" setting while on battery.
//   - caffeinate is always started with -w <our pid>, so it exits if this app
//     dies. A crash can never leave the Mac stuck awake.
//   - Timed sessions end on wall-clock time (endDate), checked by a 30s tick
//     and backed by caffeinate -t. NSTimer alone does not count system sleep.
// gotchas:
//   - The IOPS power notification callback is a C function pointer and cannot
//     capture context; it reaches the app through the global `app`.
//   - Menu text stays ASCII (owner preference). SF Symbols are images.
//   - A second instance (login agent + manual open) quits at launch.
//   - NSApplication.shared is created before App(); otherwise the statusItem
//     initializer aborts in CGSConnectionByID (seen 2026-12-28).
// last-touched: 2026-12-28
// ---

import AppKit
import IOKit.ps

enum Session {
    case off
    case on(until: Date?)   // nil = until turned off
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private var session: Session = .off
    private var proc: Process?
    private var tick: Timer?

    private let acOnlyKey = "onlyWhileCharging"
    private var onlyWhileCharging: Bool {
        get { UserDefaults.standard.bool(forKey: acOnlyKey) }
        set { UserDefaults.standard.set(newValue, forKey: acOnlyKey) }
    }

    // MARK: lifecycle

    func applicationDidFinishLaunching(_ note: Notification) {
        // One instance only: the login agent and a manual open must not
        // produce two icons and two caffeinate processes.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSStatusBar.system.removeStatusItem(statusItem)
            NSApp.terminate(nil)
            return
        }
        menu.delegate = self
        statusItem.menu = menu
        if let src = IOPSNotificationCreateRunLoopSource({ _ in app.reconcile() }, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        }
        reconcile()
    }

    func applicationWillTerminate(_ note: Notification) {
        stopCaffeinate()
    }

    // MARK: state

    private var onBattery: Bool {
        guard let snap = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(snap)?.takeUnretainedValue() as String?
        else { return false }   // no power-source info (desktop Mac) = mains power
        return type == kIOPSBatteryPowerValue
    }

    private var pausedForBattery: Bool { onlyWhileCharging && onBattery }

    /// Brings the caffeinate process, icon and tick timer in line with state.
    func reconcile() {
        if case .on(let until?) = session, until <= Date() {
            session = .off
        }

        let shouldHold: Bool
        switch session {
        case .off: shouldHold = false
        case .on: shouldHold = !pausedForBattery
        }

        if shouldHold && proc == nil { startCaffeinate() }
        if !shouldHold && proc != nil { stopCaffeinate() }

        if case .on = session {
            if tick == nil {
                tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in app.reconcile() }
            }
        } else {
            tick?.invalidate()
            tick = nil
        }

        updateIcon()
    }

    private func startCaffeinate() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        var args = ["-di", "-w", String(getpid())]
        if case .on(let until?) = session {
            args += ["-t", String(max(1, Int(until.timeIntervalSinceNow.rounded(.up))))]
        }
        p.arguments = args
        p.terminationHandler = { exited in
            DispatchQueue.main.async { app.caffeinateExited(exited) }
        }
        do {
            try p.run()
            proc = p
        } catch {
            NSLog("menubar-caffeinate: failed to start caffeinate: \(error)")
            session = .off
        }
    }

    private func stopCaffeinate() {
        guard let p = proc else { return }
        proc = nil          // clear first so the exit is seen as intentional
        p.terminate()
    }

    private func caffeinateExited(_ p: Process) {
        guard p === proc else { return }   // we stopped it on purpose
        proc = nil
        // Exited on its own: -t ran out, or it failed. Either way the
        // assertion is gone, so the session is over.
        session = .off
        reconcile()
    }

    // MARK: UI

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let held = proc != nil
        let name = held ? "cup.and.saucer.fill" : "cup.and.saucer"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Caffeinate")
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = { if case .on = session, !held { return true }; return false }()
        button.toolTip = statusText
    }

    private var statusText: String {
        switch session {
        case .off:
            return "Off"
        case .on(let until):
            if pausedForBattery { return "Paused - on battery" }
            guard let until else { return "On - until turned off" }
            return "On - \(Self.format(until.timeIntervalSinceNow)) left"
        }
    }

    private static func format(_ secs: TimeInterval) -> String {
        let mins = Int((secs / 60).rounded(.up))
        if mins < 60 { return "\(mins)m" }
        return mins % 60 == 0 ? "\(mins / 60)h" : "\(mins / 60)h \(mins % 60)m"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        if case .off = session {
            menu.addItem(item("Turn On", #selector(turnOn)))
        } else {
            menu.addItem(item("Turn Off", #selector(turnOff)))
        }

        let timed = NSMenuItem(title: "Keep Awake For", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (title, mins) in [("15 minutes", 15), ("1 hour", 60), ("2 hours", 120), ("4 hours", 240)] {
            let i = item(title, #selector(turnOnTimed(_:)))
            i.tag = mins
            sub.addItem(i)
        }
        timed.submenu = sub
        menu.addItem(timed)
        menu.addItem(.separator())

        let ac = item("Only When Plugged In", #selector(toggleOnlyWhileCharging))
        ac.state = onlyWhileCharging ? .on : .off
        menu.addItem(ac)
        menu.addItem(.separator())

        menu.addItem(item("Quit", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    // MARK: actions

    @objc private func turnOn() { restart(.on(until: nil)) }

    @objc private func turnOnTimed(_ sender: NSMenuItem) {
        restart(.on(until: Date().addingTimeInterval(TimeInterval(sender.tag * 60))))
    }

    @objc private func turnOff() {
        session = .off
        reconcile()
    }

    @objc private func toggleOnlyWhileCharging() {
        onlyWhileCharging.toggle()
        reconcile()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// A new session replaces the old one, so the caffeinate -t matches it.
    private func restart(_ s: Session) {
        stopCaffeinate()
        session = s
        reconcile()
    }
}

// NSApplication.shared must exist before App(): App's statusItem property
// talks to the window server, and aborts if no app connection is up yet.
let nsApp = NSApplication.shared
nsApp.setActivationPolicy(.accessory)
let app = App()
nsApp.delegate = app
nsApp.run()
