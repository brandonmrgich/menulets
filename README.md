# menubar-stacks

Dock-style stacks in the menu bar. Each folder inside the stacks root,
`~/Library/Application Support/Stacks`, gets its own menu bar icon. Click
the icon to list the folder's items with their real icons, with subfolders as submenus. Choose an
item to open it. One Swift file, no settings window, no permissions.

## Making stacks

Choose **Edit Stacks...** from any stack menu to open the root in Finder. A stack is any folder,
symlink to a folder, or Finder alias to a folder directly inside the root. The icon appears or
disappears as soon as you add or remove one.

```sh
S="$HOME/Library/Application Support/Stacks"
mkdir -p "$S/Audio"
ln -s "/Applications/Logic Pro.app" "$S/Audio/"
ln -s "/System/Applications/Utilities/Audio MIDI Setup.app" "$S/Audio/"
echo "symbol=speaker.wave.2" > "$S/Audio/.stack"

ln -s ~/Downloads "$S/Downloads"              # an existing folder as a stack
printf 'symbol=arrow.down.circle\nsort=recent\n' > ~/Downloads/.stack
```

In Finder, Cmd-Option-drag something into a stack folder to make an alias.

## Per-stack settings: `<stack>/.stack`

| Key      | Values                                   | Default  |
| -------- | ---------------------------------------- | -------- |
| `symbol` | any SF Symbol name (`display`, `mic`, `gamecontroller`) | `folder` |
| `sort`   | `name` (items, then submenus) or `recent` (newest first) | `name`   |

A new `.stack` file takes effect right away. If you edit an existing one in place, the change
shows the next time you open that stack. A menu lists up to 60 items, and "Open in Finder" shows the rest.

## Menu bar dropdowns

Some apps, such as MonitorControl and SoundID Reference, also have their own menu bar icon. When you
choose one of these apps in a stack, its menu bar dropdown opens instead of its full window. If the
app isn't running, it launches in the background and then shows its dropdown. Hold Option to
change the item to "Full Window" for a normal open. Apps without a menu bar icon open normally.

This needs Accessibility permission. To grant it, choose **Enable Menu Bar Dropdowns...** in any stack
menu. Without it, every app opens normally.

macOS ties the permission to the app's signature, so create a signing certificate once. This
lets the permission survive rebuilds:

1. Open Keychain Access and choose Certificate Assistant > Create a Certificate.
2. Name it `Stacks Dev`, set Identity Type to Self Signed Root and Certificate Type to Code Signing, then click Create.
3. Run `./install.sh`. The first build asks for keychain access; choose Always Allow.
4. Run `tccutil reset Accessibility local.menubar-stacks`, then grant the permission once.

## Layout

New icons start alphabetical. Cmd-drag to rearrange, and the position is remembered for each stack name.

## Build and install

```sh
./install.sh               # build, copy to ~/Applications, start now and at login
./install.sh --uninstall   # remove the login agent and the app (your stacks are untouched)
./build.sh                 # build only -> build/Stacks.app
```

Requires Xcode and macOS 13+, arm64. A stack that points into Downloads, Documents or Desktop
shows one macOS privacy prompt, either at launch or when the stack is added.
