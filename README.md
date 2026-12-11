# signed-binaries-homebrew

A Homebrew tap of tmux and mosh builds that embed an `Info.plist` into their binaries at link time, so they can reach local-network addresses on macOS Tahoe and later.

| Formula | Stock formula | Embedded binaries |
|---|---|---|
| `signed-tmux` | `tmux` | `tmux` |
| `signed-mosh` | `mosh` | `mosh-server`, `mosh-client` (`mosh` is a Perl script and is not changed) |

Both are generated from the stock homebrew-core formulas by `scripts/generate-formula.sh`.

## The problem

Problem description adapted from [Fixing tmux Local Network Access on macOS](https://colosieve.com/posts/fixing-tmux-local-network-privacy-macos/) by colosieve (Colonel's Pensieve, 2025-10-30).

On macOS Tahoe (and potentially earlier versions), connections from unsigned third-party tools to local network addresses (like `192.168.x.x`) are silently blocked with a "no route to host" error. The same tools work when run directly from Terminal.app or inside a system binary such as `screen`, but fail when run inside Homebrew-installed tmux:

```
Terminal.app (signed)
  └─ go run my_app.go (Homebrew, unsigned)              → works
Terminal.app (signed)
  └─ screen (/usr/bin/screen, signed)
      └─ go run my_app.go (Homebrew, unsigned)          → works
Terminal.app (signed)
  └─ tmux (Homebrew, unsigned)
      └─ go run my_app.go (Homebrew, unsigned)          → "no route to host"
```

System binaries such as `/usr/bin/curl` and `/usr/bin/ssh` work everywhere because Apple signs them. The same applies to Node.js and Python scripts. curl can reach the server while the app fails against the same IP, and the error gives no hint of a permissions problem.

The colosieve post's best guess is that macOS Local Network Privacy checks the parent process chain and only permits local network access when every process in the chain is signed. That guess is based on observed behavior and has not been confirmed from macOS internals.

The fix described there is to embed an `Info.plist` containing `NSLocalNetworkUsageDescription` into the binary with `-Wl,-sectcreate,__TEXT,__info_plist,Info.plist`, then codesign it. This tap applies that approach to `tmux`, `mosh-server`, and `mosh-client`.


## Install

```bash
brew tap $(whoami)/proper-binaries https://github.com/s-daveb/signed-binaries-homebrew.git
brew install signed-tmux
```

Or from a local clone (Homebrew only installs formulae from taps, so tap the clone; the tap is a git clone, so commit changes first):

```bash
brew tap $(whoami)/proper-binaries "$PWD"
brew trust $(whoami)/proper-binaries
brew install --HEAD $(whoami)/proper-binaries/signed-tmux
```

Replace `signed-tmux` with `signed-mosh` for mosh.

Each formula conflicts with its stock formula, so uninstall `tmux` or `mosh` first if it is installed.

After installing, restart running servers so the new binaries are used:

```bash
tmux kill-server
```

End existing mosh sessions and reconnect; a running `mosh-server` keeps the old binary.

## Generating the formulas

```bash
scripts/generate-formula.sh            # all packages
scripts/generate-formula.sh tmux       # one package
scripts/generate-formula.sh mosh
```

Each package is defined in `scripts/packages/<package>.sh`. The stock formula is downloaded from homebrew-core unless a path is given as the second argument (single package only). The output path is the third argument.

## Code signing

Formulas are signed only when an identity is specified at generation time. Otherwise the binaries keep the linker's signature.

- Set `CODESIGN_IDENTITY` when generating to embed that identity in the formula's `codesign` step.
- If `CODESIGN_IDENTITY` is unset and the keychain has more than one valid code-signing identity, the generator runs `scripts/select-codesign-identity.sh` to pick one.

To list identities:

```bash
security find-identity -p codesigning -v
```

To generate signed formulas:

```bash
CODESIGN_IDENTITY="Apple Development: Your Name (TEAMID)" scripts/generate-formula.sh
```

The generated formulas don't look up an identity at install time.


## How it works

Each generated formula's `install` method:

1. Writes a minimal `Info.plist` (bundle identifier and `NSLocalNetworkUsageDescription` from the package file) into the build directory.
2. Appends `-Wl,-sectcreate,__TEXT,__info_plist,<plist>` to `LDFLAGS`, so the linker embeds the plist in the `__TEXT,__info_plist` section.
3. Runs the standard `configure` and `make install`. Upstream source is not modified.
4. Codesigns the package's binaries with the embedded identity, only if one was specified at generation time.

The `test` block checks that `otool -l` reports the `__info_plist` section in each embedded binary.

## Verify

```bash
otool -l "$(which tmux)" | grep __info_plist
otool -l "$(which mosh-server)" | grep __info_plist
otool -l "$(which mosh-client)" | grep __info_plist
codesign -dv --verbose=4 "$(which tmux)"
```

For the full plist contents and signature details, see the commands in `AGENTS.md`.

## Test local network access

```bash
# Start a server on a LAN address, then:
tmux new -s test
curl https://192.168.50.2       # should connect
```
