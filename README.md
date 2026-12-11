# signed-tmux

A Homebrew formula for tmux (generated from the stock Homebrew tmux formula, currently 3.8a) that embeds an `Info.plist` into the binary at link time, so tmux can reach local-network addresses (192.168.x.x) on macOS Tahoe and later.

## Install

```bash
brew tap s-daveb/signed-tmux https://github.com/s-daveb/signed-tmux.git
brew install signed-tmux
```

Or from a local clone (Homebrew only installs formulae from taps, so tap the clone; the tap is a git clone, so commit changes first):

```bash
brew tap s-daveb/signed-tmux "$PWD"
brew trust s-daveb/signed-tmux
brew install --HEAD s-daveb/signed-tmux/signed-tmux
```

`signed-tmux` conflicts with the stock `tmux` formula, so uninstall `tmux` first if it is installed.

After installing, restart any running tmux server so the new binary is used:

```bash
tmux kill-server
```

## How it works

The formula's `install` method:

1. Writes a minimal `Info.plist` (bundle identifier `com.github.tmux`, plus `NSLocalNetworkUsageDescription`) into the build directory.
2. Appends `-Wl,-sectcreate,__TEXT,__info_plist,<plist>` to `LDFLAGS`, so the linker embeds the plist in the `__TEXT,__info_plist` section.
3. Runs the standard `configure` and `make install`. tmux source is not modified.

The `test` block runs `tmux -V` and checks that `otool -l` reports the `__info_plist` section.

## Verify

```bash
otool -l "$(which tmux)" | grep __info_plist
codesign -dv "$(which tmux)"
```

## Test local network access

```bash
# Start a server on a LAN address, then:
tmux new -s test
curl https://192.168.50.2       # should connect
```
