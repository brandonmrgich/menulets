# menubar-stacks

One menu bar icon that opens a menu of your apps, organized in folders. The menu lists
`~/Library/Application Support/Stacks` (the root). Items there open directly, and each folder
becomes a submenu, nested as deep as your folders go. Items show their real icons. One Swift file,
no settings window, no permissions.

## What goes in it

Apps that open a full window, like Google Drive or a plugin manager. Apps with a small menu bar
dropdown, like Macs Fan Control or MonitorControl, stay in the menu bar where that dropdown lives.

## Organizing

Choose **Edit Stacks...** to open the root in Finder. Put apps or files there for the top level, and
make folders for submenus. In Finder, Cmd-Option-drag something to make an alias. A submenu can
also be a symlink or alias to an existing folder. Changes show the next time you open the menu.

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

```sh
./install.sh               # build, copy to ~/Applications, start now and at login
./install.sh --uninstall   # remove the login agent and the app (your folders are untouched)
./build.sh                 # build only -> build/Stacks.app
```

Requires Xcode and macOS 13+, arm64. A folder that points into Downloads, Documents or Desktop
shows one macOS privacy prompt the first time its submenu opens.
