# menulets

Small native macOS menu bar apps ("menulets"), written in plain AppKit with no Xcode project and no
dependencies. Each one does a single job and stays out of the way: no Dock icon, one copy, starts
at login.

<img src="docs/stacks-menu.webp" width="520" alt="The Stacks menu open from the menu bar, with the Audio submenu showing apps and nested folders">

*Stacks: one menu bar icon for your full-window apps, in nested folders.*

<img src="docs/stacks-icon-picker.webp" width="380" alt="Stacks editor: a folder tree of apps with the icon picker open">

*Its editor: add apps, make folders, drag to reorganize, pick each folder's icon.*

Each app lives in its own folder, and they all share one build and install path.

| App | What it does |
|---|---|
| [`apps/caffeinate`](apps/caffeinate/README.md) | Keeps the Mac awake: on/off, timed sessions, optional "only when plugged in". |
| [`apps/stacks`](apps/stacks/README.md) | One menu bar icon with a menu of your full-window apps, organized in folders, plus an editor window. |

## Build and install

```sh
scripts/install-app.sh apps/stacks               # build, copy to ~/Applications, start now and at login
scripts/install-app.sh apps/stacks --uninstall   # remove the login agent and the app
scripts/build-app.sh apps/stacks                 # build only -> apps/stacks/build/<Name>.app
```

Requires Xcode (its toolchain is called directly, no Xcode project) and macOS 13+, arm64.

## Conventions

Every app here follows the same rules:

- **No Dock icon.** It's an accessory app (`LSUIElement`). A hidden main menu provides Cmd-W, Cmd-Q
  and text editing in any window it opens.
- **One copy.** A second launch quits itself.
- **Starts at login** through a user LaunchAgent labelled with its bundle ID. Choosing Quit keeps it
  quit until the next login.
- **Hardened runtime, ad-hoc signed**, no entitlements.
- **ASCII-only** menu and window text.
- **Stable bundle IDs.** Settings, menu bar positions and the login agent are keyed on them, so
  never rename one.

## Adding an app

1. Make `apps/<name>/` with its Swift sources (`main.swift` holds the top-level code) and an `app.env`:
   ```sh
   NAME=MyApp                    # executable and .app name
   BUNDLE_ID=local.menubar-myapp
   ```
2. Run `scripts/install-app.sh apps/<name>`.

## License

MIT, see [LICENSE](LICENSE).
