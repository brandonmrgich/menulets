# Stacks

One menu bar icon that opens a menu of your apps, organized in folders. The menu lists
`~/Library/Application Support/Stacks` (the root). Items there open directly, and each folder
becomes a submenu, nested as deep as your folders go. Items show their real icons. Two Swift files,
no permissions.

<img src="../../docs/stacks-menu.webp" width="520" alt="The Stacks menu open from the menu bar, with the Audio submenu showing apps and nested folders">

<img src="../../docs/stacks-editor.webp" width="380" alt="Edit Stacks window showing Google Drive, an Audio folder with submenus, and a Display folder">

## What goes in it

Apps that open a full window, like Google Drive or a plugin manager. Apps with a small menu bar
dropdown, like Macs Fan Control or MonitorControl, stay in the menu bar where that dropdown lives.

## Organizing

Choose **Edit Stacks...** to open the editor:

- **Add Apps...** adds apps or folders to the selected folder, or to the top level.
- **New Folder** makes a submenu. Double-click any name to rename it.
- **Remove** (or Delete) takes entries out of the menu. Apps are never deleted, and removed
  entries go to the Trash.
- **Icon** picks a folder's symbol. With nothing selected, it sets the menu bar icon.
- Drag apps from Finder onto a folder, or drag rows to move them between folders.

The menu is always alphabetical: items first, then folders. Changes show the next time you open it.
Everything is plain files in the root, so **Show in Finder** works for anything else. From a shell:

```sh
S="$HOME/Library/Application Support/Stacks"
ln -s "/Applications/Google Drive.app" "$S/"          # top level
mkdir -p "$S/Audio"
ln -s "/System/Applications/Utilities/Audio MIDI Setup.app" "$S/Audio/"
echo "symbol=waveform" > "$S/Audio/.stack"             # submenu icon
```

## Settings: `<folder>/.stack`

| Key      | Values                                   | Default  |
| -------- | ---------------------------------------- | -------- |
| `symbol` | any SF Symbol name (`display`, `waveform`, `gamecontroller`). The root's sets the menu bar icon, and a folder's sets its icon in the menu. | `square.stack` (menu bar), folder icon (submenus) |
| `sort`   | `name` (items, then submenus) or `recent` (newest first) | `name`   |

A menu lists up to 60 items, and "Open in Finder" shows the rest.

## Build and install

From the repo root (see the [top-level README](../../README.md)):

```sh
scripts/install-app.sh apps/stacks               # build, install, start now and at login
scripts/install-app.sh apps/stacks --uninstall   # remove the login agent and the app (your folders stay)
```

A folder that points into Downloads, Documents or Desktop
shows one macOS privacy prompt the first time its submenu opens.
