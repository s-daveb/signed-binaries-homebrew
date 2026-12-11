# Signed-Tmux Homebrew Formula Details

## Overview

This Homebrew formula provides a patched version of tmux with an embedded Info.plist and code signature to enable local network access on macOS Tahoe and later.

## Key Changes from Standard Homebrew tmux

### 1. **Info.plist Embedding**
- **What Changed**: The formula now creates an Info.plist file during the build process
- **How It Works**: The linker flag `-Wl,-sectcreate,__TEXT,__info_plist,Info.plist` embeds the plist into the binary's __TEXT segment
- **Why It Matters**: macOS looks for this plist to understand the application's bundle information and permissions

```ruby
env["LDFLAGS"] = "-Wl,-sectcreate,__TEXT,__info_plist,#{plist_file}"
system "./configure", *args, "LDFLAGS=#{env['LDFLAGS']}"
```

### 2. **Code Signing**
- **What Changed**: The compiled binary is code-signed with an ad-hoc certificate after installation
- **Command Used**: `codesign -s - -f #{tmux_bin}`
- **Why It Matters**: Provides a valid signature that macOS uses when evaluating local network access

```ruby
tmux_bin = bin/"tmux"
system "codesign", "-s", "-", "-f", tmux_bin
```

### 3. **Conflict Declaration**
- **What Changed**: The formula explicitly declares a conflict with the standard `tmux` formula
- **Why It Matters**: Prevents installation conflicts and makes it clear to users they can't have both

```ruby
conflicts_with "tmux", because: "signed-tmux provides a code-signed version of tmux with Info.plist for local network access"
```

### 4. **Build Configuration Changes**
- **UTF-8 Processing**: Disabled with `--disable-utf8proc` (reduces build complexity)
- **Debug Symbols**: Disabled with `--disable-debug`
- **Utempter**: Enabled with `--enable-utempter` (for session tracking)

### 5. **Post-Install Verification**
The formula automatically verifies the build was successful:
```ruby
# Verify the signature and embedding
ohai "Verifying Info.plist embedding..."
result = `otool -l #{tmux_bin} | grep -c __info_plist`
```

### 6. **User-Friendly Caveats**
The formula displays important information after installation:
- Instructions to restart the tmux server
- Verification commands
- Reference to the original blog post

## Formula Structure

```ruby
class SignedTmux < Formula
  # Metadata
  desc "..."              # Description
  homepage "..."          # Project homepage
  url "..."              # Source download URL
  sha256 "..."           # Checksum for verification
  license "ISC"          # License type

  # Dependencies
  depends_on "libevent"  # Required library
  depends_on "ncurses"   # Required library

  # Conflicts
  conflicts_with "tmux"  # Prevent dual installation

  def install
    # Create Info.plist file
    # Configure build with linker flags
    # Compile
    # Code sign
    # Verify
  end

  def caveats
    # Post-install messages
  end

  test do
    # Basic functionality test
  end
end
```

## Dependencies Explained

| Dependency | Purpose | Why Needed |
|-----------|---------|-----------|
| `libevent` | Event notification library | tmux uses it for event handling |
| `ncurses` | Terminal control library | Required for terminal UI rendering |

## Build Process Flow

```
1. Create Info.plist in build directory
   ↓
2. Prepare build arguments (--prefix, --disable-utf8proc, etc.)
   ↓
3. Set LDFLAGS with plist embedding directive
   ↓
4. Run ./configure with all arguments and LDFLAGS
   ↓
5. Run make and make install
   ↓
6. Code sign the installed binary with codesign -s -
   ↓
7. Verify Info.plist was embedded using otool
   ↓
8. Verify code signature is valid
   ↓
9. Display user-friendly caveats
```

## Info.plist Contents Explained

```xml
<key>CFBundleIdentifier</key>
<string>com.github.tmux</string>
```
- Unique identifier for macOS to track the application
- Must follow reverse-domain notation

```xml
<key>NSLocalNetworkUsageDescription</key>
<string>tmux needs access to the local network...</string>
```
- **Critical**: Explains to macOS why local network access is needed
- This is what enables the permission

```xml
<key>CFBundleVersion</key>
<string>#{version}</string>
```
- Version matches the tmux version being compiled
- Dynamically updated from the formula

## Configuration Arguments Explained

| Argument | Purpose |
|----------|---------|
| `--prefix=#{prefix}` | Install location (Homebrew managed) |
| `--disable-utf8proc` | Don't use external UTF-8 library |
| `--disable-debug` | Smaller binary, no debug symbols |
| `--enable-utempter` | Session tracking support |

## Verification Steps Included

The formula automatically:
1. ✓ Checks Info.plist section exists: `otool -l tmux \| grep __info_plist`
2. ✓ Verifies code signature: `codesign -v tmux`
3. ✓ Tests basic functionality: `tmux -V`

## How It Solves the Local Network Issue

**Before (Standard tmux):**
```
Terminal.app (signed) 
  → tmux (unsigned, no plist)
    → child process
      → attempted connection to 192.168.x.x
        → BLOCKED by macOS local network privacy
```

**After (Signed-tmux):**
```
Terminal.app (signed)
  → tmux (signed, WITH plist + NSLocalNetworkUsageDescription)
    → child process
      → attempted connection to 192.168.x.x
        → ALLOWED: Parent process has explicit permission
```

## Important Notes for Users

1. **Must Restart tmux Server**: Just detaching isn't enough; must kill-server
2. **Ad-hoc Signature**: The `-s -` flag creates a local-only signature (no certificate needed)
3. **Conflict with standard tmux**: Users must uninstall `tmux` before installing `signed-tmux`
4. **Version Tracking**: The embedded version automatically updates with formula updates

## Testing the Formula

```bash
# Test Info.plist embedding
otool -l $(which tmux) | grep __info_plist

# Extract and view
segedit $(which tmux) -extract __TEXT __info_plist /tmp/tmux-plist.txt
cat /tmp/tmux-plist.txt

# Verify signature
codesign -dvvv $(which tmux) | head -20

# Functional test
tmux -V
```

## Troubleshooting Guide

| Problem | Cause | Solution |
|---------|-------|----------|
| Info.plist not embedded | Linker flag not applied | Check build log for LDFLAGS |
| Signature invalid | Sign failed during install | Re-run `scripts/sign-binary.sh` |
| Conflict error | Standard tmux still installed | `brew uninstall tmux` first |
| Still blocked | tmux server not restarted | `tmux kill-server` then restart |

## References

- [Original Blog Post](https://colosieve.com/posts/fixing-tmux-local-network-privacy-macos/)
- [Homebrew Formula Documentation]([URL_137])
- [Apple Code Signing Guide]([URL_138])
- [macOS Security Overview]([URL_139])
