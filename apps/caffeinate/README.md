# menubar-caffeinate

A menu bar toggle for `caffeinate`. One Swift file, no Xcode project, no Dock icon.

## Menu

- Status line: Off / On - until turned off / On - 42m left / Paused - on battery
- Turn On / Turn Off
- Keep Awake For: 15 minutes, 1 hour, 2 hours, 4 hours
- Only When Plugged In: pauses while on battery and resumes when plugged in.
  A timed session keeps counting down while paused. The setting persists.
- Quit (Cmd-Q)

When it's holding the Mac awake, the icon is a filled cup. When it's off, the icon is an outlined cup. When paused, the icon is dimmed.

## How it works

The app runs `/usr/bin/caffeinate -di -w <app pid>` as a child process, adding `-t <secs>` for timed
sessions. `-w` makes caffeinate exit when the app does, so a crash can't leave the
Mac stuck awake. Power-source changes come from IOKit power-source notifications.

## Build and install

From the repo root (see the [top-level README](../../README.md)):

```sh
scripts/install-app.sh apps/caffeinate               # build, install, start now and at login
scripts/install-app.sh apps/caffeinate --uninstall   # remove the login agent and the app
```

Run the install again after code changes. It replaces the running copy. Turning keep-awake back
on is up to you; only "Only When Plugged In" is remembered.

## Verify

```sh
pmset -g assertions | grep -i caffeinate     # present when on, gone when off/paused
```
