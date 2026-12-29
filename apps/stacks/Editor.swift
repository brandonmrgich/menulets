// ---
// label: menubar-stacks editor
// role: The "Edit Stacks" window. An outline of the stacks root (folders
//   and items, in menu order) with Add Apps, New Folder, Remove, an icon
//   picker, drag and drop, and rename by double-click. Every action is a
//   plain file operation in the root; the menu picks changes up when it
//   next opens.
// invariants:
//   - The filesystem is the model. Each action edits files, then reload()
//     rebuilds the tree from disk; nothing is cached across actions.
//   - Items are links (symlinks) to apps. Remove sends the entry to the
//     Trash: for a link that is only the link, never the app, and a real
//     folder (with anything you put in it) stays recoverable.
//   - Folders load only when expanded, and a link to the destination or a
//     folder above it is refused. A linked folder can be huge or loop back
//     to the root, so the tree is never walked whole.
//   - Order is the menu's order (contents(of:)), so there is no drag to
//     reorder: drops always land ON a folder.
//   - The icon picker writes only the symbol= line of <folder>/.stack and
//     keeps its other keys. With nothing selected it sets the root's,
//     which is the menu bar icon.
// gotchas:
//   - An accessory app has no menu bar, so Cmd-W and text-editing keys come
//     from the hidden main menu that makeMainMenu() builds.
//   - Menu text stays ASCII (owner preference).
// last-touched: 2026-12-28
// ---

import AppKit

/// One row: an entry in the stacks root, or the root itself.
final class Node: NSObject {
    let url: URL
    let folder: URL?          // resolved target when this entry is a folder
    private var loadedChildren: [Node]?

    init(url: URL) {
        self.url = url
        folder = url == stacksRoot ? stacksRoot : resolvedFolder(url)
    }

    /// Read from disk on first use only. Lazy on purpose: a linked folder can
    /// be huge or loop back on itself, so the tree is never walked whole.
    var children: [Node] {
        if let loadedChildren { return loadedChildren }
        let list = folder.map { f in
            contents(of: f, sortRecent: StackSettings(folder: f).sortRecent).map(Node.init(url:))
        } ?? []
        loadedChildren = list
        return list
    }

    /// Children already read, without touching the disk.
    var knownChildren: [Node] { loadedChildren ?? [] }
}

/// Folder symbols offered in the icon picker. nil = default.
let iconChoices: [(String, String?)] = [
    ("Default", nil), ("Stack", "square.stack"), ("Folder", "folder"),
    ("Waveform", "waveform"), ("Music", "music.note"), ("Keys", "pianokeys"),
    ("Headphones", "headphones"), ("Mic", "mic"), ("Display", "display"),
    ("Film", "film"), ("Camera", "camera"), ("Photo", "photo"),
    ("Brush", "paintbrush"), ("Hammer", "hammer"), ("Tools", "wrench.and.screwdriver"),
    ("Terminal", "terminal"), ("Code", "chevron.left.forwardslash.chevron.right"),
    ("Games", "gamecontroller"), ("Cloud", "cloud"), ("Documents", "doc"),
    ("Tray", "tray.full"), ("Globe", "globe"), ("Bolt", "bolt"), ("Star", "star"),
]

final class StacksOutlineView: NSOutlineView {
    var onDelete: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        // Delete or Forward Delete removes the selection.
        if event.keyCode == 51 || event.keyCode == 117 { onDelete?() } else { super.keyDown(with: event) }
    }
}

final class EditorWindowController: NSWindowController, NSWindowDelegate,
    NSOutlineViewDataSource, NSOutlineViewDelegate, NSTextFieldDelegate {

    private var root = Node(url: stacksRoot)
    private let outline = StacksOutlineView()
    private let iconLabel = NSTextField(labelWithString: "Menu bar icon:")
    private let iconPopup = NSPopUpButton()
    private let removeButton = NSButton(title: "Remove", target: nil, action: nil)

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 520),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "Edit Stacks"
        window.minSize = NSSize(width: 380, height: 300)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("StacksEditor")   // restores a saved frame
        super.init(window: window)
        window.delegate = self
        buildUI()
        reload()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: layout

    private func buildUI() {
        guard let content = window?.contentView else { return }

        let add = NSButton(title: "Add Apps...", target: self, action: #selector(addApps))
        let newFolder = NSButton(title: "New Folder", target: self, action: #selector(newFolder))
        removeButton.target = self
        removeButton.action = #selector(removeSelected)
        for (title, symbol) in iconChoices {
            iconPopup.addItem(withTitle: title)
            iconPopup.lastItem?.image = symbol.flatMap { symbolImage($0, fallback: "folder") }
            iconPopup.lastItem?.representedObject = symbol
        }
        iconPopup.target = self
        iconPopup.action = #selector(iconChosen)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let top = NSStackView(views: [add, newFolder, removeButton, spacer, iconLabel, iconPopup])
        top.orientation = .horizontal
        top.spacing = 8

        let column = NSTableColumn(identifier: .init("name"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.allowsMultipleSelection = true
        outline.autoresizesOutlineColumn = true
        outline.dataSource = self
        outline.delegate = self
        outline.doubleAction = #selector(renameClicked)
        outline.target = self
        outline.onDelete = { [weak self] in self?.removeSelected() }
        outline.registerForDraggedTypes([.fileURL])
        outline.setDraggingSourceOperationMask([.move, .link], forLocal: true)
        outline.setDraggingSourceOperationMask([.copy], forLocal: false)

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        let finder = NSButton(title: "Show in Finder", target: self, action: #selector(showInFinder))
        finder.bezelStyle = .inline
        let hint = NSTextField(labelWithString: "Drag apps from Finder onto a folder. Double-click to rename.")
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.lineBreakMode = .byTruncatingTail
        let bottom = NSStackView(views: [hint, NSView(), finder])
        bottom.orientation = .horizontal

        let stack = NSStackView(views: [top, scroll, bottom])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            top.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            bottom.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
        ])
    }

    // MARK: model

    /// Rebuilds the tree from disk, keeping expanded folders and selection.
    func reload(select: [URL] = []) {
        let expanded = Set(knownNodes(root).filter { outline.isItemExpanded($0) }.map(\.url))
        let selected = select.isEmpty ? selectedNodes.map(\.url) : select
        root = Node(url: stacksRoot)
        outline.reloadData()
        restoreExpanded(root, expanded)
        for url in select { expandParents(of: url) }
        let rows = knownNodes(root).filter { selected.contains($0.url) }.map { outline.row(forItem: $0) }.filter { $0 >= 0 }
        outline.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
        updateControls()
    }

    /// Nodes already loaded (expanded folders), never reading the disk.
    private func knownNodes(_ n: Node) -> [Node] { n.knownChildren + n.knownChildren.flatMap(knownNodes) }

    /// Re-expands the folders that were open, loading only those.
    private func restoreExpanded(_ n: Node, _ expanded: Set<URL>) {
        for c in n.children where c.folder != nil && expanded.contains(c.url) {
            outline.expandItem(c)
            restoreExpanded(c, expanded)
        }
    }

    /// Opens the folders on the way to `url`, descending only into folders
    /// whose path contains it, so nothing else is read.
    private func expandParents(of url: URL) {
        var n = root
        while let next = n.children.first(where: { c in
            guard let f = c.folder else { return false }
            return url.path.hasPrefix(f.path + "/")
        }) {
            outline.expandItem(next)
            n = next
        }
    }

    private var selectedNodes: [Node] {
        outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) as? Node }
    }

    /// Where new things go: the selected folder, else the selected item's
    /// folder, else the root.
    private var targetFolder: URL {
        guard let n = selectedNodes.first else { return stacksRoot }
        if let f = n.folder { return f }
        return (outline.parent(forItem: n) as? Node)?.folder ?? stacksRoot
    }

    private func uniqueURL(in dir: URL, name: String) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var url = dir.appendingPathComponent(name)
        var i = 2
        // attributesOfItem does not follow links, so a broken link counts too.
        while (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil {
            url = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)")
            i += 1
        }
        return url
    }

    private func fail(_ error: Error) {
        guard let window else { return }
        NSAlert(error: error).beginSheetModal(for: window)
    }

    // MARK: actions

    @objc private func addApps() {
        let panel = NSOpenPanel()
        panel.message = "Choose apps (or folders) to add to \(displayName(targetFolder))"
        panel.prompt = "Add"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        let dest = targetFolder
        panel.beginSheetModal(for: window!) { [weak self] response in
            guard response == .OK, let self else { return }
            self.link(panel.urls, into: dest)
        }
    }

    /// Adds links to `urls` inside `dir`, skipping ones already there.
    private func link(_ urls: [URL], into dir: URL) {
        let existing = Set(((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .map { $0.resolvingSymlinksInPath().path })
        var added: [URL] = []
        var refused: [String] = []
        for src in urls where !existing.contains(src.resolvingSymlinksInPath().path) {
            // A link to the destination or any folder above it would make the
            // menu contain itself.
            let target = src.resolvingSymlinksInPath().path
            let destPath = dir.resolvingSymlinksInPath().path
            if destPath == target || destPath.hasPrefix(target + "/") {
                refused.append(src.lastPathComponent)
                continue
            }
            let dst = uniqueURL(in: dir, name: src.lastPathComponent)
            do {
                try FileManager.default.createSymbolicLink(at: dst, withDestinationURL: src.resolvingSymlinksInPath())
                added.append(dst)
            } catch { fail(error) }
        }
        reload(select: added)
        if !refused.isEmpty, let window {
            let alert = NSAlert()
            alert.messageText = "Can't add \(refused.joined(separator: ", "))"
            alert.informativeText = "A folder can't be added inside itself, or inside a folder it already contains."
            alert.beginSheetModal(for: window)
        }
    }

    @objc private func newFolder() {
        let dst = uniqueURL(in: targetFolder, name: "New Folder")
        do {
            try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: false)
        } catch { return fail(error) }
        reload(select: [dst])
        let row = outline.selectedRow
        if row >= 0 { outline.editColumn(0, row: row, with: nil, select: true) }
    }

    @objc private func removeSelected() {
        let nodes = selectedNodes
        guard !nodes.isEmpty, let window else { return }
        // A linked folder loses only its link, so only real folders with
        // contents need a confirmation.
        let fullFolders = nodes.filter {
            $0.folder != nil && (try? $0.url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink != true
                && !$0.children.isEmpty
        }
        let go = {
            for n in nodes {
                do { try FileManager.default.trashItem(at: n.url, resultingItemURL: nil) } catch { self.fail(error) }
            }
            self.reload()
        }
        guard !fullFolders.isEmpty else { return go() }
        let alert = NSAlert()
        alert.messageText = fullFolders.count == 1
            ? "Remove \"\(displayName(fullFolders[0].url))\" and everything in it?"
            : "Remove \(fullFolders.count) folders and everything in them?"
        alert.informativeText = "Your apps are not deleted. The entries move to the Trash, so you can put them back."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { if $0 == .alertFirstButtonReturn { go() } }
    }

    @objc private func renameClicked() {
        let row = outline.clickedRow
        if row >= 0 { outline.editColumn(0, row: row, with: nil, select: true) }
    }

    @objc private func iconChosen() {
        let symbol = iconPopup.selectedItem?.representedObject as? String
        let folder = selectedNodes.first?.folder ?? stacksRoot
        let file = folder.appendingPathComponent(".stack")
        var lines = ((try? String(contentsOf: file, encoding: .utf8)) ?? "")
            .split(whereSeparator: \.isNewline).map(String.init)
            .filter { $0.split(separator: "=", maxSplits: 1).first?.trimmingCharacters(in: .whitespaces) != "symbol" }
        if let symbol { lines.insert("symbol=\(symbol)", at: 0) }
        do {
            if lines.isEmpty { try? FileManager.default.removeItem(at: file) }
            else { try (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8) }
        } catch { return fail(error) }
        if folder == stacksRoot { app.refreshIcon() }
        reload()
    }

    @objc private func showInFinder() {
        let urls = selectedNodes.map(\.url)
        NSWorkspace.shared.activateFileViewerSelecting(urls.isEmpty ? [stacksRoot] : urls)
    }

    // MARK: controls

    private func updateControls() {
        let sel = selectedNodes
        removeButton.isEnabled = !sel.isEmpty
        // Icon applies to one selected folder, or with nothing selected to
        // the root (the menu bar icon). An app has its own icon.
        let folder: URL? = sel.isEmpty ? stacksRoot : (sel.count == 1 ? sel[0].folder : nil)
        iconPopup.isEnabled = folder != nil
        iconLabel.stringValue = sel.isEmpty ? "Menu bar icon:" : "Folder icon:"
        let current = folder.flatMap { StackSettings(folder: $0).symbol }
        let index = iconChoices.firstIndex { $0.1 == current } ?? 0
        iconPopup.selectItem(at: index)
    }

    func outlineViewSelectionDidChange(_ notification: Notification) { updateControls() }

    func windowDidBecomeKey(_ notification: Notification) { reload() }

    // MARK: data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        ((item as? Node) ?? root).children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        ((item as? Node) ?? root).children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? Node)?.folder != nil
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? Node else { return nil }
        let id = NSUserInterfaceItemIdentifier("cell")
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? {
            let c = NSTableCellView()
            c.identifier = id
            let image = NSImageView()
            let text = NSTextField(labelWithString: "")
            text.isEditable = true
            text.delegate = self
            text.lineBreakMode = .byTruncatingTail
            for v in [image, text] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; c.addSubview(v) }
            c.imageView = image
            c.textField = text
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 2),
                image.centerYAnchor.constraint(equalTo: c.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 16),
                image.heightAnchor.constraint(equalToConstant: 16),
                text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 6),
                text.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -2),
                text.centerYAnchor.constraint(equalTo: c.centerYAnchor),
            ])
            return c
        }()
        cell.textField?.stringValue = displayName(node.url)
        cell.imageView?.image = entryIcon(node.url)
        return cell
    }

    // MARK: rename

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = obj.object as? NSTextField else { return }
        let row = outline.row(for: field)
        guard row >= 0, let node = outline.item(atRow: row) as? Node else { return }
        var name = field.stringValue.trimmingCharacters(in: .whitespaces)
        let ext = node.url.pathExtension
        // Names show without ".app"; keep the extension on disk.
        if !ext.isEmpty && node.folder == nil && (name as NSString).pathExtension != ext { name += ".\(ext)" }
        guard !name.isEmpty, !name.contains("/"), name != node.url.lastPathComponent else {
            field.stringValue = displayName(node.url)
            return
        }
        let dst = node.url.deletingLastPathComponent().appendingPathComponent(name)
        do { try FileManager.default.moveItem(at: node.url, to: dst) } catch {
            field.stringValue = displayName(node.url)
            return fail(error)
        }
        reload(select: [dst])
    }

    // MARK: drag and drop

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        (item as? Node)?.url as NSURL?
    }

    func outlineView(_ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo,
                     proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
        // Order is by name, so a drop always lands ON a folder (or the root).
        var target = item as? Node
        if let t = target, t.folder == nil { target = outlineView.parent(forItem: t) as? Node }
        outlineView.setDropItem(target, dropChildIndex: NSOutlineViewDropOnItemIndex)
        let dest = target?.folder ?? stacksRoot
        let urls = droppedURLs(info)
        if urls.isEmpty { return [] }
        if info.draggingSource as? NSOutlineView === outlineView {
            // Never into itself or its own subfolder.
            let ok = urls.allSatisfy { src in
                !(dest.path + "/").hasPrefix(src.path + "/") && src.deletingLastPathComponent() != dest
            }
            return ok ? .move : []
        }
        return .link
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo,
                     item: Any?, childIndex index: Int) -> Bool {
        let dest = (item as? Node)?.folder ?? stacksRoot
        let urls = droppedURLs(info)
        if info.draggingSource as? NSOutlineView === outlineView {
            var moved: [URL] = []
            for src in urls {
                let dst = uniqueURL(in: dest, name: src.lastPathComponent)
                do { try FileManager.default.moveItem(at: src, to: dst); moved.append(dst) } catch { fail(error) }
            }
            reload(select: moved)
        } else {
            link(urls, into: dest)
        }
        return true
    }

    private func droppedURLs(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                            options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
}

/// The hidden main menu: gives the editor Cmd-W, Cmd-Q and the standard
/// text-editing keys while renaming. An accessory app shows no menu bar.
func makeMainMenu() -> NSMenu {
    let main = NSMenu()
    let appItem = NSMenuItem()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    appMenu.addItem(withTitle: "Quit Stacks", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appItem.submenu = appMenu
    main.addItem(appItem)

    let editItem = NSMenuItem()
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editItem.submenu = edit
    main.addItem(editItem)
    return main
}
