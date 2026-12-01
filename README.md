# reconnected

A small native macOS command-line tool for timed keep-awake sessions and optional mouse movement. No runtime dependencies, accounts, or network access.

```sh
reconnected start 6h
reconnected restart 1h30m
reconnected status
reconnected stop
```

## Install with Homebrew

Requires macOS 13 or later and Xcode Command Line Tools with Swift 5.9 or later. Homebrew builds the executable from source.

```sh
brew tap skarveo/reconnected https://github.com/skarveo/reconnected.git
brew install skarveo/reconnected/reconnected
```

For mouse movement, run `reconnected configure` and approve the macOS permission request. To keep the Mac awake without moving the pointer, run `reconnected start 6h --no-mouse`.

If you installed an earlier build from the local development tap, stop your session and run `brew uninstall reconnected/local/reconnected` before installing the public formula. Run `reconnected configure` after switching installations.

## Usage

```sh
reconnected start 6h                        # run in the background
reconnected restart 1h30m                   # replace the current session
reconnected start 45m --interval 15s        # move every 15 seconds
reconnected start 2h --distance 2           # move 2 screen points
reconnected start 2h --no-mouse             # only prevent idle sleep
reconnected status                         # deadline and remaining time
reconnected status --json                  # machine-readable status
reconnected stop                           # safe to run more than once
reconnected configure                      # request background mouse permission
reconnected permissions                    # show background permission setup
reconnected --version
```

Durations require units: `s`, `m`, `h`, or `d`, in descending order. Examples: `90s`, `1h30m`, `1.5h`. A decimal is allowed only on the final component. Session durations must be at least 1 second and at most 365 days. Mouse intervals range from 1 second to 1 day; distance is a whole number from 1 to 100 screen points. Defaults: 30 seconds, 1 point.

`start` refuses to replace a running session. `restart` validates its arguments before stopping the existing session. The new background worker checks its own mouse permission during startup. The terminal command does not post events and does not need mouse permission. A launch failure after that point is reported; the previous session cannot be restored automatically.

## Mouse permission

Run `reconnected configure` to request mouse permission for the installed background executable. Approve the macOS dialog or enable the executable in the settings pane that opens. Run the command again to confirm approval. You can use this command during a timed session.

For manual setup, run `reconnected permissions` to print the exact installed executable path. Open **System Settings → Privacy & Security → Device Control and Data Access** (called **Accessibility** on older macOS versions). Click **+**, press **Cmd+Shift+G**, paste the printed path, add the executable, and enable it.

Only the background executable needs mouse permission; Terminal, iTerm, or another launching app does not. The worker checks its own authorization when starting. Homebrew upgrades or rebuilding the executable may require authorizing it again.

`--no-mouse` needs no Accessibility permission. A background worker checks its own authorization before reporting readiness; the command reports an error if the worker cannot post events.

## Behavior

- Uses a per-user launchd job that survives closing the terminal. It does not start automatically at login and ends at logout/reboot.
- Holds native macOS assertions to prevent idle system and display sleep. Assertions are released when the session stops or the worker exits.
- Periodically moves the pointer slightly and returns it only if it is still where the tool left it. Skips movement during a drag or recently observed mouse use.
- A session has an absolute deadline. Explicit sleep, closing the lid, shutdown, or a managed lock policy can still interrupt activity. After waking, an expired session exits.
- It does not change network connectivity or control any application's presence status. Keeping a Mac awake does not guarantee that Teams or another service will show you as available.
- Does not adopt or stop pre-existing `caffeinate`/mouse scripts.

State, the launchd property list, and the latest worker log live in `~/Library/Application Support/reconnected/`. Use `RECONNECTED_HOME=/absolute/path` for an independent state directory; integration tests use this to avoid changing your session. Stop a session using the same state directory used to start it. The directory is private to your user. Commands serialize changes to prevent duplicate workers.

## Uninstall

```sh
reconnected stop
brew uninstall skarveo/reconnected/reconnected
brew untap skarveo/reconnected
```

After stopping, you may remove `~/Library/Application Support/reconnected/` to delete residual configuration and logs.

## Build and test

```sh
swift test
swift build -c release
python3 scripts/integration.py "$(swift build -c release --show-bin-path)/reconnected"
```

On Swift 6.4 toolchains where the default test runner cannot find the XCTest bundle, use `swift test --build-system native` (a deprecated but currently supported backend). Release builds use the default backend.

The integration test needs a logged-in macOS GUI session. It uses real launchd jobs and brief `--no-mouse` power assertions; it cleans up its isolated session afterward. Mouse authorization and visible cursor movement require a separate manual smoke check on a Mac with permission granted.

## Releasing a version

The Homebrew tap lives in this repository under `Formula/reconnected.rb`. For each release, tag the tested source commit with its version (for example, `v0.1.1`) and push the tag. Download the GitHub source archive for that tag, compute its SHA-256 with `shasum -a 256`, and update the formula URL, checksum, and version test on the default branch. Existing users can then run `brew update` and `brew upgrade skarveo/reconnected/reconnected`.

For local packaging experiments, `python3 scripts/package.py` generates an archive and development tap under `dist/`.
