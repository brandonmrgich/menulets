// ---
// label: menubar-stacks app
// role: Single-file AppKit menu bar app. Each folder inside
//   ~/Library/Application Support/Stacks (the root) becomes one menu bar icon;
//   clicking it lists that folder's items (real icons, subfolders as
//   submenus) and choosing one opens it. Dock stacks, at the top.
// invariants:
//   - The root is the only configuration; every stack menu has "Edit
//     Stacks..." to open it in Finder. A stack is any folder, symlink to a
//     folder, or Finder alias to a folder directly inside it. Add or remove
//     one and the icon appears or goes. The root and each stack folder are
//     watched, and opening a stack menu also calls reconcile().
//   - Name order lists items first, then a divider, then submenus.
//   - Folder contents are read lazily on every menu open, never cached, so a
//     menu always shows the folder as it is now.
//   - Optional per-stack settings live in <stack>/.stack as key=value lines:
//     symbol=<SF Symbol name>, sort=name|recent. Unknown keys are ignored.
//   - Status items carry autosaveName "stack.<name>", so a Cmd-drag position
//     survives rebuilds and relaunches.
// gotchas:
//   - Packages (.app, .logicx, .component) are directories on disk but are
//     items, not submenus: checked with isPackageKey.
//   - A stack pointing at Downloads, Documents or Desktop triggers one macOS
//     privacy prompt when its folder watcher opens (launch or when added).
//   - NSApplication.shared must exist before App(): NSStatusBar aborts in
//     CGSConnectionByID otherwise (seen in menubar-caffeinate 2026-12-28).
//   - Aliases resolve with .withoutUI + .withoutMounting: listing a menu must
//     never mount a server or show a login prompt. An alias to an unmounted
//     volume lists as a plain item; opening it mounts on the user's click.
//   - Menu text stays ASCII (owner preference).
// last-touched: 2026-12-28
// ---

import AppKit

let stacksRoot = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Stacks")
let maxItems = 60
let iconSize = NSSize(width: 16, height: 16)

// MARK: - Folder model

/// The folder a URL stands for, following symlinks and Finder aliases.
/// nil when it is a file or a package.
func resolvedFolder(_ url: URL) -> URL? {
    var target = url.resolvingSymlinksInPath()
    if (try? target.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true,
       let r = try? URL(resolvingAliasFileAt: target, options: [.withoutUI, .withoutMounting]) {
        target = r
    }
    let v = try? target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    guard v?.isDirectory == true, v?.isPackage != true else { return nil }
    return target
}

struct StackSettings {
    var symbol = "folder"
    var sortRecent = false

    init(folder: URL) {
        guard let text = try? String(contentsOf: folder.appendingPathComponent(".stack"), encoding: .utf8)
        else { return }
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            switch parts[0] {
            case "symbol": symbol = parts[1]
            case "sort": sortRecent = parts[1] == "recent"
            default: break
            }
        }
    }
}

func contents(of folder: URL, sortRecent: Bool) -> [URL] {
    let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey, .localizedNameKey]
    let urls = (try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
    if sortRecent {
        func date(_ u: URL) -> Date {
            let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey])
            return v?.addedToDirectoryDate ?? v?.contentModificationDate ?? .distantPast
        }
        return urls.sorted { date($0) > date($1) }
    }
    // Items first, then submenus (folders), each in Finder's name order.
    return urls.sorted {
        let (a, b) = (resolvedFolder($0) != nil, resolvedFolder($1) != nil)
        if a != b { return b }
        return displayName($0).localizedStandardCompare(displayName($1)) == .orderedAscending
    }
}

func displayName(_ url: URL) -> String {
    FileManager.default.displayName(atPath: url.path)
}

// MARK: - Menus

/// A menu that lists one folder, rebuilt each time it opens.
final class FolderMenu: NSMenu, NSMenuDelegate {
    let folder: URL
    let isRoot: Bool

    init(folder: URL, isRoot: Bool) {
        self.folder = folder
        self.isRoot = isRoot
        super.init(title: displayName(folder))
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("not used") }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // Rewriting an existing .stack in place changes no directory entry,
        // so the watchers miss it; opening the menu catches it.
        if isRoot { app.reconcile() }
        removeAllItems()
        let settings = StackSettings(folder: folder)
        let urls = contents(of: folder, sortRecent: isRoot && settings.sortRecent)

        if urls.isEmpty {
            let empty = NSMenuItem(title: "Empty", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            addItem(empty)
        }

        var lastWasFile = false
        for url in urls.prefix(maxItems) {
            let isFolder = resolvedFolder(url) != nil
            // In name order, a divider separates the items from the submenus.
            if isFolder && lastWasFile && !(isRoot && settings.sortRecent) { addItem(.separator()) }
            lastWasFile = !isFolder
            let item = NSMenuItem(title: displayName(url), action: #selector(App.openItem(_:)), keyEquivalent: "")
            item.target = app
            item.representedObject = url
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = iconSize
            item.image = icon
            if let sub = resolvedFolder(url) {
                item.submenu = FolderMenu(folder: sub, isRoot: false)
            }
            addItem(item)
        }

        addItem(.separator())
        let more = urls.count > maxItems ? " (\(urls.count - maxItems) more)" : ""
        let finder = NSMenuItem(title: "Open in Finder\(more)", action: #selector(App.openItem(_:)), keyEquivalent: "")
        finder.target = app
        finder.representedObject = folder
        addItem(finder)

        if isRoot {
            addItem(.separator())
            let edit = NSMenuItem(title: "Edit Stacks...", action: #selector(App.openItem(_:)), keyEquivalent: "")
            edit.target = app
            edit.representedObject = stacksRoot
            addItem(edit)
            let quit = NSMenuItem(title: "Quit Stacks", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
            addItem(quit)
        }
    }
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate {
    /// Stack folder name -> its menu bar icon.
    private var items: [String: NSStatusItem] = [:]
    private var emptyItem: NSStatusItem?
    /// Watched folder -> its watcher: the root plus every stack folder, so a
    /// new stack and a changed .stack file both refresh the icons at once.
    private var watchers: [URL: DispatchSourceFileSystemObject] = [:]

    func applicationDidFinishLaunching(_ note: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        try? FileManager.default.createDirectory(at: stacksRoot, withIntermediateDirectories: true)
        reconcile()
    }

    /// Makes the menu bar icons match the folders in the stacks root.
    func reconcile() {
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: stacksRoot, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        var stacks: [String: URL] = [:]
        for url in entries {
            if let folder = resolvedFolder(url) { stacks[url.lastPathComponent] = folder }
        }

        for (name, item) in items where stacks[name] == nil {
            NSStatusBar.system.removeStatusItem(item)
            items[name] = nil
        }
        // Add in reverse name order: macOS puts each new item to the left, so
        // the first launch reads alphabetically left to right.
        for name in stacks.keys.sorted(by: >) {
            let folder = stacks[name]!
            let item = items[name] ?? {
                let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                i.autosaveName = "stack.\(name)"
                items[name] = i
                return i
            }()
            if (item.menu as? FolderMenu)?.folder != folder {
                let menu = FolderMenu(folder: folder, isRoot: true)
                item.menu = menu
            }
            let settings = StackSettings(folder: folder)
            let image = NSImage(systemSymbolName: settings.symbol, accessibilityDescription: name)
                ?? NSImage(systemSymbolName: "folder", accessibilityDescription: name)
            image?.isTemplate = true
            item.button?.image = image
            item.button?.toolTip = name
        }

        updateEmptyState(isEmpty: stacks.isEmpty)
        updateWatchers(Set(stacks.values).union([stacksRoot]))
    }

    private func updateWatchers(_ wanted: Set<URL>) {
        for (url, src) in watchers where !wanted.contains(url) {
            src.cancel()
            watchers[url] = nil
        }
        for url in wanted where watchers[url] == nil {
            let fd = open(url.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let src = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
            src.setEventHandler { app.reconcile() }
            src.setCancelHandler { close(fd) }
            src.resume()
            watchers[url] = src
        }
    }

    /// With no stacks, one icon explains how to add some.
    private func updateEmptyState(isEmpty: Bool) {
        if !isEmpty {
            if let e = emptyItem { NSStatusBar.system.removeStatusItem(e) }
            emptyItem = nil
            return
        }
        guard emptyItem == nil else { return }
        let e = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "square.stack", accessibilityDescription: "Stacks")
        image?.isTemplate = true
        e.button?.image = image
        let menu = NSMenu()
        let hint = NSMenuItem(title: "No stacks yet: add folders in Edit Stacks", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)
        let open = NSMenuItem(title: "Edit Stacks...", action: #selector(openItem(_:)), keyEquivalent: "")
        open.target = self
        open.representedObject = stacksRoot
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Stacks", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        e.menu = menu
        emptyItem = e
    }

    @objc func openItem(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }
}

// NSApplication.shared must exist before App() creates any status item.
let nsApp = NSApplication.shared
nsApp.setActivationPolicy(.accessory)
let app = App()
nsApp.delegate = app
nsApp.run()
