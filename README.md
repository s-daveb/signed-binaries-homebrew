# signed-tmux

A patched Homebrew formula for tmux with embedded Info.plist to enable local network access on macOS Tahoe and later.

## Problem

On macOS Tahoe (26.0+), unsigned third-party tools running within unsigned parent processes (like tmux from Homebrew) are blocked from accessing local network addresses (192.168.x.x). This manifests as cryptic "no route to host" errors when connecting to local services.

**Example:**
```
# Outside tmux - works fine
$ go run my_app.go  # Connects to 192.168.50.2 ✅

# Inside tmux - fails  
$ tmux new -s test
$ go run my_app.go  # ERROR: no route to host ❌
```

The issue occurs when the entire process chain consists of unsigned binaries. System-signed binaries (curl, ssh) always work. The solution is to embed an Info.plist into the tmux binary and code-sign it.

## Solution

This formula:
1. **Embeds Info.plist** into the tmux binary at build time using linker flags
2. **Code-signs the binary** with a self-signed certificate
3. **Marks it as conflicting** with the standard Homebrew tmux formula

The embedded Info.plist provides macOS with:
- A bundle identifier (`com.github.tmux`)
- Local network usage description
- Version information

## Building

### Prerequisites
- Xcode Command Line Tools installed
- macOS Tahoe or later (Sonoma also confirmed affected)

### Installation

#### Method 1: Add as a Homebrew tap (Recommended)

```bash
brew tap s-daveb/signed-tmux https://github.com/s-daveb/signed-tmux.git
brew install signed-tmux
```

#### Method 2: Local installation

```bash
# Clone this repository
git clone https://github.com/s-daveb/signed-tmux.git.git
cd signed-tmux

# Build and install
brew install --HEAD ./Formula/signed-tmux.rb
```

### Manual Build & Install

```bash
# Download tmux source
wget https://github.com/tmux/tmux/releases/download/3.5a/tmux-3.5a.tar.gz
tar xzf tmux-3.5a.tar.gz
cd tmux-3.5a

# Run the build script from the tmux source directory
~/Developer/signed-tmux/scripts/build-with-plist.sh

# Install
sudo cp ./tmux /usr/local/bin/tmux
```

## Verification

After installation, verify the Info.plist was embedded:

```bash
# Check if __info_plist section exists
otool -l $(which tmux) | grep "__info_plist"

# Extract and view the embedded plist
segedit $(which tmux) -extract __TEXT __info_plist /tmp/tmux-info.plist
cat /tmp/tmux-info.plist

# Verify code signature
codesign -dvvv $(which tmux) 2>&1 | head -20
```

## Testing Local Network Access

1. Start a local server on a private IP (192.168.x.x)
2. Launch tmux
3. Run your application that connects to the local server
4. It should now successfully connect!

```bash
# Example: curl to local network inside tmux
tmux kill-server  # Restart to load new binary
tmux new -s test
curl https://192.168.50.2  # Should work now!
```

## Architecture

```
├── Formula/
│   └── signed-tmux.rb              # Homebrew formula
├── scripts/
│   ├── build-with-plist.sh         # Build script with plist embedding
│   ├── verify-plist.sh             # Verification script
│   └── sign-binary.sh              # Code signing script
├── patches/
│   └── info.plist                  # Embedded Info.plist content
├── README.md                        # This file
├── LICENSE                          # MIT License
└── .gitignore                       # Git ignore patterns
```

## Formula Details

The formula:
- Conflicts with `tmux` (standard Homebrew formula)
- Provides identical functionality to standard tmux
- Adds embedded Info.plist during compilation
- Automatically code-signs the resulting binary

## Code Signing Details

The binary is signed with an ad-hoc self-signed certificate using:
```bash
codesign -s - -f /path/to/tmux
```

The `-s -` parameter creates an ad-hoc signature without requiring a development certificate, suitable for local use.

## Troubleshooting

### "no route to host" still occurring
1. Ensure you've restarted the tmux server:
   ```bash
   tmux kill-server
   tmux new -s test
   ```
2. Verify the Info.plist is embedded:
   ```bash
   otool -l $(which tmux) | grep -c "__info_plist"
   ```
   Should return `1`

### Codesign verification fails
If you see "invalid signature", try re-signing:
```bash
./scripts/sign-binary.sh
```

### Permission denied on installation
You may need sudo for the final install step if tmux is in a protected location:
```bash
sudo ./scripts/build-with-plist.sh
```

## Implementation Details

### Info.plist Embedding

The linker flag used during compilation:
```
LDFLAGS="-Wl,-sectcreate,__TEXT,__info_plist,Info.plist"
```

This creates a custom section in the TEXT segment containing the Info.plist file.

### Formula Customization

The Homebrew formula applies the patch and linker flags during build:
1. Patches the configure step to find Info.plist
2. Passes the linker flags during compilation
3. Calls the code-signing script post-install

## References

- [Fixing tmux Local Network Access on macOS](https://colosieve.com/posts/fixing-tmux-local-network-privacy-macos/)
- [macOS Code Signing Documentation](https://developer.apple.com/documentation/xcode/using-the-latest-code-signing-features)
- [Apple Local Network Privacy](https://developer.apple.com/documentation/bundleresources/information_property_list)

## License

MIT License - See LICENSE file for details

## Contributing

Contributions welcome! Please submit pull requests to the main repository.

## Support

For issues related to:
- **Local network access**: See the [original blog post](https://colosieve.com/posts/fixing-tmux-local-network-privacy-macos/)
- **This formula**: Open an issue in this repository
- **tmux itself**: Visit [tmux GitHub repository](https://github.com/tmux/tmux)
