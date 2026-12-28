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

```sh
./build.sh                                   # -> build/Caffeinate.app
cp -R build/Caffeinate.app ~/Applications/
open ~/Applications/Caffeinate.app
```

Requires Xcode (uses its toolchain directly) and macOS 13+, arm64.

## Verify

```sh
pmset -g assertions | grep -i caffeinate     # present when on, gone when off/paused
```

## Not yet

- Launch at login. This would use a user LaunchAgent, because `SMAppService` is unreliable on ad-hoc-signed apps.
