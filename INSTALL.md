# Installation Guide for signed-tmux

## Quick Start (Recommended)

### Method 1: Using Homebrew Tap (Recommended)

```bash
# Add the tap
brew tap $(whoami)/proper-binaries https://github.com/s-daveb/signed-tmux.git

# Install signed-tmux
brew install signed-tmux

# Verify installation
otool -l $(which tmux) | grep __info_plist
```

### Method 2: Local Installation from Repository

```bash
# Clone the repository
git clone https://github.com/s-daveb/signed-tmux.git.git
cd signed-tmux

# Install from local formula
brew install --HEAD ./Formula/signed-tmux.rb
```

## Prerequisites

Before installing, ensure you have:

1. **macOS Tahoe or later** (or Sonoma/Ventura if experiencing the issue)
2. **Homebrew installed**: [https://brew.sh](https://brew.sh)
3. **Xcode Command Line Tools**:
   ```bash
   xcode-select --install
   ```
4. **Standard tmux uninstalled** (if previously installed via Homebrew):
   ```bash
   brew uninstall tmux
   ```

## Step-by-Step Installation

### Step 1: Verify Prerequisites

```bash
# Check Homebrew is installed
brew --version

# Check Xcode CLT is installed
xcode-select -p  # Should output /Applications/Xcode.app/Contents/Developer

# Check tmux is not already installed (or is standard version)
brew list tmux 2>/dev/null || echo "tmux not installed"
```

### Step 2: Uninstall Standard tmux (if needed)

```bash
# Remove standard tmux if installed
brew uninstall tmux

# Verify it's removed
which tmux
# Should show nothing, or the system tmux at /usr/bin/tmux
```

### Step 3: Add the Tap (Option 1) or Install Directly (Option 2)

**Option 1: Add Tap (Recommended)**
```bash
brew tap $(whoami)/proper-binaries https://github.com/s-daveb/signed-tmux.git
brew install signed-tmux
```

**Option 2: Install from Local Repository**
```bash
git clone https://github.com/s-daveb/signed-tmux.git.git
cd signed-tmux
brew install --HEAD ./Formula/signed-tmux.rb
```

### Step 4: Verify Installation

```bash
# Check tmux version
tmux -V

# Verify Info.plist is embedded
otool -l $(which tmux) | grep __info_plist
# Expected output: sectname __info_plist

# View the embedded plist
segedit $(which tmux) -extract __TEXT __info_plist /tmp/tmux-info.plist
cat /tmp/tmux-info.plist

# Verify code signature
codesign -dvvv $(which tmux) | head -20
# Should show "Identifier=com.github.tmux" and valid signature
```

### Step 5: Restart Your tmux Server

**IMPORTANT**: This step is critical. Simply detaching from sessions won't work.

```bash
# Kill all tmux sessions
tmux kill-server

# Restart tmux with a new session
tmux new -s work

# Verify inside tmux
# Try connecting to a local network resource
curl 192.168.1.1  # Replace with your local IP
```

## Verification Script

A verification script is included in the repository:

```bash
# Run from the repository root
./scripts/verify-plist.sh

# Or on an installed binary
./scripts/verify-plist.sh /opt/homebrew/bin/tmux
```

The script will:
- ✓ Confirm binary is executable
- ✓ Check for Info.plist section
- ✓ Extract and display plist content
- ✓ Verify code signature
- ✓ Show binary architecture

## Troubleshooting

### "No route to host" Still Occurring

**Problem**: Even after installation, connections to local network still fail inside tmux

**Solutions**:
1. **Restart tmux server** (most common issue):
   ```bash
   tmux kill-server
   tmux new -s test
   ```

2. **Verify Info.plist is embedded**:
   ```bash
   otool -l $(which tmux) | grep __info_plist
   # Should output: 1 (indicating one match)
   
   # If no output, reinstall:
   brew uninstall signed-tmux
   brew install signed-tmux
   ```

3. **Check macOS version**:
   ```bash
   sw_vers
   # Should be Tahoe (26.x) or later (or Sonoma/Ventura if affected)
   ```

### "conflicts with tmux" Error

**Problem**: "another formula tmux conflicts with signed-tmux"

**Solution**:
```bash
# Remove the standard tmux first
brew uninstall tmux

# Then install signed-tmux
brew install signed-tmux
```

### Installation Fails During Build

**Problem**: Build error during `brew install`

**Solutions**:
1. **Clean previous failed builds**:
   ```bash
   brew cleanup signed-tmux
   rm -rf ~/Library/Caches/Homebrew/signed-tmux*
   ```

2. **Reinstall with verbose output**:
   ```bash
   brew install -v signed-tmux
   ```

3. **Check dependencies are installed**:
   ```bash
   brew install libevent ncurses
   ```

4. **Update Homebrew**:
   ```bash
   brew update
   brew upgrade
   ```

### Code Signature Verification Fails

**Problem**: `codesign -v` returns an error

**Solutions**:
1. **Re-sign the binary**:
   ```bash
   ./scripts/sign-binary.sh /opt/homebrew/bin/tmux
   # or
   sudo ./scripts/sign-binary.sh /opt/homebrew/bin/tmux
   ```

2. **Reinstall the formula**:
   ```bash
   brew uninstall signed-tmux
   brew install signed-tmux
   ```

## Uninstallation

To uninstall and return to standard tmux:

```bash
# Kill all tmux sessions
tmux kill-server

# Uninstall signed-tmux
brew uninstall signed-tmux

# Remove the tap (if added)
brew untap $(whoami)/proper-binaries

# Optionally reinstall standard tmux
brew install tmux
```

## Manual Installation (Advanced)

If you need to build manually without Homebrew:

```bash
# Clone tmux source
git clone https://github.com/tmux/tmux.git
cd tmux
git checkout <latest>  # or desired version

# Copy Info.plist
cp /path/to/signed-tmux/Info.plist .

# Build with plist embedding
cd /path/to/signed-tmux
./scripts/build-with-plist.sh

# Install
sudo cp tmux /usr/local/bin/tmux

# Verify
otool -l /usr/local/bin/tmux | grep __info_plist
```

## Getting Help

If you encounter issues:

1. **Check the original blog post**: https://colosieve.com/posts/fixing-tmux-local-network-privacy-macos/

2. **Review the formula details**: See `FORMULA_DETAILS.md`

3. **Run verification script**:
   ```bash
   ./scripts/verify-plist.sh
   ```

4. **Check tmux logs**:
   ```bash
   brew log signed-tmux
   ```

5. **Report issues** to the repository with output from:
   ```bash
   sw_vers
   tmux -V
   brew list signed-tmux
   otool -l $(which tmux) | grep -A 5 __info_plist
   ```

## Post-Installation Tips

### Testing Local Network Access

Create a simple test to verify local network access is working:

```bash
# Start tmux
tmux new -s test

# Inside tmux, test connection to local IP
curl http://192.168.1.1  # Replace with your local IP
ping 192.168.1.1
ssh user@192.168.1.100

# Or run your application that needs local network
go run app.go
node app.js
python app.py
```

### Session Persistence

Remember that after installing signed-tmux:
- Old tmux sessions may still reference the old binary in memory
- You MUST run `tmux kill-server` to fully restart
- New sessions will use the signed version

### Version Updates

When a new version of tmux is released:

```bash
# Update signed-tmux
brew upgrade signed-tmux

# Kill and restart server
tmux kill-server
tmux new -s work
```

## Support for Multiple Shells

Signed-tmux works seamlessly with all shells:

```bash
# In bash
tmux new -s bash-session

# In zsh
tmux new -s zsh-session

# In fish
tmux new -s fish-session
```

The Info.plist permission applies to the tmux process and its children regardless of shell.
