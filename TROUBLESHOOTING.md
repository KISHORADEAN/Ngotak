# Troubleshooting

Start with menu bar → **Check Accessibility Permission…**. Most problems are
permission problems.

## "Nothing happens when I press a shortcut"

1. Is the menu bar icon present? If not, Ngotak is not running.
2. Does **Check Accessibility Permission…** say permission is granted?
3. Is the frontmost app one that refuses Accessibility changes? Try Finder or
   Safari first.
4. Is the shortcut actually bound? **Settings → Shortcuts** shows the current
   binding; a blank row means unbound.
5. Does another app own the shortcut? macOS gives the keystroke to one app.
   Change one of the two bindings.

## Ngotak is not in the Accessibility list

- Make sure you are running the copy in `/Applications`, not a build in
  `dist/` or `.build/`.
- Use the **+** button in System Settings → Privacy & Security →
  Accessibility and select `Ngotak.app`.
- A rebuilt binary is a different code identity to macOS. Remove the old
  entry, add the new one, relaunch.

## I granted permission but it still does not work

Quit Ngotak completely (menu bar → **Quit Ngotak**) and open it again. TCC
grants apply at process start. If it still fails, toggle the switch off and on
in System Settings, then relaunch.

## Permission was revoked while Ngotak was running

Ngotak detects this when it next becomes active and shows a warning with a
button to open the right settings pane. Re-enable, then relaunch.

## Windows move but land slightly off

- Check **Settings → General → Gaps** — a non-zero gap intentionally insets windows.
- On a mixed-DPI setup, verify the window is on the display you expect.
  Ngotak converts between Accessibility (top-left origin) and Cocoa
  (bottom-left origin) coordinates using the main display's height.
- If a window refuses to shrink below a size, the app enforces a minimum size;
  Ngotak cannot override it.

## A window vanished after Stash or Throw

Stash parks windows at the screen edge and Throw moves them to another
display. Use the matching **Unstash** action, or **Stash → Unstash All**.
If the target display was disconnected, reconnect it and unstash.

## Spaces actions beep or do nothing

Spaces integration uses private SkyLight APIs. It can fail when:

- macOS changed the symbols (unsupported future release)
- Mission Control shortcuts were remapped (Ngotak simulates ⌃← / ⌃→)
- the window's Space cannot be determined (full-screen apps, some panels)

Normal snapping is unaffected. See
[SECURITY.md](SECURITY.md#private-api-disclosure).

## Layout restore opened the wrong windows

Layouts match by bundle identifier and window title. Titles change when a
document is renamed or a web page navigates. Re-save the layout after big
changes. Windows on a disconnected display are skipped, not moved.

## Settings reset or a file was quarantined

Ngotak never silently overwrites a file it cannot read. A corrupt store is
renamed to `<name>.corrupt-<timestamp>` in
`~/Library/Application Support/Ngotak/`. Inspect it, fix it, and rename it
back, or start fresh.

## "Launch at Login" does not stick

- Toggle it off and on in Settings to rewrite
  `~/Library/LaunchAgents/com.ngotak.app.plist`.
- If you moved the app, the stored path is stale; toggling refreshes it.
- Check `launchctl print gui/$(id -u)/com.ngotak.app` for the registered job.

## Two Ngotak icons in the menu bar

Ngotak refuses to run twice: a second launch activates the existing instance
and exits. If you still see two icons, one is a stale process from an older
build — quit both and start one.

## Resetting everything

```sh
# quit Ngotak first
rm -rf ~/Library/Application\ Support/Ngotak
rm -f ~/Library/LaunchAgents/com.ngotak.app.plist
```

Then grant Accessibility again on next launch.

## Collecting diagnostics

```sh
/Applications/Ngotak.app/Contents/MacOS/Ngotak --shortcut-collisions
/Applications/Ngotak.app/Contents/MacOS/Ngotak --spaces-dump
/Applications/Ngotak.app/Contents/MacOS/Ngotak --layout-dump
```

These print to stdout and exit; they do not change your configuration. When
reporting a bug, include the output of the first command and your macOS
version.
