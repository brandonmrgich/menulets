// ---
// label: menubar-stacks app
// role: Single-file AppKit menu bar app with ONE menu bar icon. Its menu
//   lists ~/Library/Application Support/Stacks (the root): items there open
//   directly, and each folder becomes a submenu (Audio, Display, ...),
//   nested as deep as the folders go. Choosing an item opens it.
// invariants:
//   - The root is the only configuration. "Edit Stacks..." opens the editor
//     window (Editor.swift), which only edits files there. A submenu is any
//     folder, symlink to a folder, or Finder alias to a folder.
//   - Every menu reads its folder each time it opens, never cached, so no
//     file watching is needed: the menu always shows the folder as it is now.
//   - Name order lists items first, then a divider, then submenus.
//   - Optional settings live in <folder>/.stack as key=value lines:
//     symbol=<SF Symbol name> (the root's sets the menu bar icon, a
//     submenu's sets its icon in the menu), sort=name|recent.
//   - The status item has autosaveName "stacks.main", so a Cmd-drag position
//     survives relaunches.
// gotchas:
//   - Packages (.app, .logicx, .component) are directories on disk but are
//     items, not submenus: checked with isPackageKey.
//   - NSApplication.shared must exist before App(): NSStatusBar aborts in
//     CGSConnectionByID otherwise (seen in menubar-caffeinate 2026-12-28).
//   - Aliases resolve with .withoutUI + .withoutMounting: listing a menu must
//     never mount a server or show a login prompt. An alias to an unmounted
//     volume lists as a plain item; opening it mounts on the user's click.
//   - Menu text stays ASCII (owner preference).
//   - Scope: stacks hold apps that open a full window. Apps with their own
//     menu bar dropdown stay in the menu bar. Pressing other apps' icons via
//     Accessibility and a collapsible hidden section were built and removed
//     as too complex (see git history at 316e90d, 2026-12-28). One icon per
//     top-level folder was replaced by this single icon the same day.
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
    var symbol: String?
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

/// Finder's name for an entry, without ".app". Links to apps (which most
/// entries are) don't get Finder's hidden-extension treatment, so strip it.
func displayName(_ url: URL) -> String {
    let name = FileManager.default.displayName(atPath: url.path)
    return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
}

func symbolImage(_ name: String?, fallback: String) -> NSImage? {
    let image = name.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        ?? NSImage(systemSymbolName: fallback, accessibilityDescription: nil)
    image?.isTemplate = true
    return image
}

/// The icon shown for an entry: a folder's own .stack symbol if it has
/// one, else the Finder icon. Shared by the menu and the editor.
func entryIcon(_ url: URL) -> NSImage {
    if let folder = resolvedFolder(url), let name = StackSettings(folder: folder).symbol,
       let image = symbolImage(name, fallback: "folder") {
        return image
    }
    let icon = NSWorkspace.shared.icon(forFile: url.path)
    icon.size = iconSize
    return icon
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
        if isRoot { app.refreshIcon() }
        removeAllItems()
        let settings = StackSettings(folder: folder)
        let urls = contents(of: folder, sortRecent: settings.sortRecent)

        if urls.isEmpty {
            let empty = NSMenuItem(title: isRoot ? "No stacks yet: add folders in Edit Stacks" : "Empty",
                                   action: nil, keyEquivalent: "")
            empty.isEnabled = false
            addItem(empty)
        }

        var lastWasFile = false
        for url in urls.prefix(maxItems) {
            let sub = resolvedFolder(url)
            // In name order, a divider separates the items from the submenus.
            if sub != nil && lastWasFile && !settings.sortRecent { addItem(.separator()) }
            lastWasFile = sub == nil
            let item = NSMenuItem(title: displayName(url), action: #selector(App.openItem(_:)), keyEquivalent: "")
            item.target = app
            item.representedObject = url
            if let sub { item.submenu = FolderMenu(folder: sub, isRoot: false) }
            item.image = entryIcon(url)
            addItem(item)
        }

        addItem(.separator())
        let more = urls.count > maxItems ? " (\(urls.count - maxItems) more)" : ""
        if isRoot {
            let edit = NSMenuItem(title: "Edit Stacks...\(more)", action: #selector(App.showEditor), keyEquivalent: "")
            edit.target = app
            addItem(edit)
            addItem(NSMenuItem(title: "Quit Stacks", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        } else {
            let finder = NSMenuItem(title: "Open in Finder\(more)", action: #selector(App.openItem(_:)), keyEquivalent: "")
            finder.target = app
            finder.representedObject = folder
            addItem(finder)
        }
    }
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func applicationDidFinishLaunching(_ note: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSStatusBar.system.removeStatusItem(statusItem)
            NSApp.terminate(nil)
            return
        }
        try? FileManager.default.createDirectory(at: stacksRoot, withIntermediateDirectories: true)
        statusItem.autosaveName = "stacks.main"
        statusItem.menu = FolderMenu(folder: stacksRoot, isRoot: true)
        statusItem.button?.toolTip = "Stacks"
        refreshIcon()
    }

    /// The menu bar icon: the root's .stack symbol, else a stack of squares.
    func refreshIcon() {
        statusItem.button?.image = symbolImage(StackSettings(folder: stacksRoot).symbol, fallback: "square.stack")
    }

    @objc func openItem(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }

    private lazy var editor = EditorWindowController()

    @objc func showEditor() {
        NSApp.activate(ignoringOtherApps: true)
        editor.showWindow(nil)
        editor.window?.makeKeyAndOrderFront(nil)
    }
}

// NSApplication.shared must exist before App() creates any status item.
let nsApp = NSApplication.shared
nsApp.setActivationPolicy(.accessory)
nsApp.mainMenu = makeMainMenu()
let app = App()
nsApp.delegate = app
nsApp.run()
