# Docket for Mac

The list in its own window, a box you can open from anywhere, and a menu bar item with how many things need you. It runs Docket (`../server`) inside itself, restarts it if it stops, and takes it down when you quit.

```bash
./build.sh install
```

That builds it, puts it in Applications and opens it. `./build.sh` only builds it, into `build/`. It needs Xcode, `xcodegen`, and Node 24 or newer.

- **Shortcut:** Option+Shift+Space opens the box. Return adds, Cmd+Return gives it to an agent. Pick another in Settings.
- **Notifications:** when one of your agents finishes, asks something or gets stuck. You can answer a question in the banner. Approving always happens in the app, where you can see the work.
- **Open at login:** off until you turn it on in Settings.
- **Links:** `docket://add` opens the box and `docket://list` the list, for Raycast or Shortcuts.
- **Closing the window** keeps it in the menu bar. Quitting stops any agent that's working, and it asks first.

If it keeps stopping, the reason is in `~/Library/Logs/Docket/docket.log`. `project.yml` is the source for the project file.
