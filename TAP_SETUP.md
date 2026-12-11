# Setting Up as a Homebrew Tap

## Overview

This `signed-tmux` repository is set up as a Homebrew tap so users can easily install it.

## Local Tap Installation

For local development and testing:

```bash
# Add the tap from your local repository
brew tap $(whoami)/proper-binaries ~/Developer/Homebrew/proper-binaries-homebrew

# Install signed-tmux
brew install signed-tmux

# Verify installation
otool -l $(which tmux) | grep __info_plist
```

**Note**: The local tap path will only work from your machine. To share with others, use the GitHub tap method below.

## GitHub Tap Installation

For users to install from GitHub:

```bash
# Add the tap
brew tap $(whoami)/proper-binaries https://github.com/s-daveb/signed-binaries-homebrew.git

# Install signed-tmux
brew install signed-tmux

# Verify installation
otool -l $(which tmux) | grep __info_plist
```

## Repository Structure

The repository follows Homebrew tap conventions:

```
signed-binaries-homebrew/
├── Formula/
│   └── signed-tmux.rb         # Main formula file
├── README.md                   # Project documentation
├── LICENSE                     # License file
├── INSTALL.md                  # Installation guide
├── FORMULA_DETAILS.md          # Technical documentation
├── Info.plist                  # Embedded plist source
├── scripts/                    # Helper scripts
│   ├── build-with-plist.sh
│   ├── sign-binary.sh
│   └── verify-plist.sh
└── .git/                       # Git repository
```

## How Homebrew Taps Work

When adding a tap, Homebrew:
1. Clones/links the repository
2. Looks for formula files in `Formula/` subdirectory
3. Makes them available for installation

The formula file at `Formula/signed-tmux.rb` is automatically discovered.

## Maintaining the Tap

### Updating the Formula

```bash
# 1. Update the formula file
vim Formula/signed-tmux.rb

# 2. Update version/sha256 as needed
# 3. Test locally
brew install -v ./Formula/signed-tmux.rb

# 4. Commit and push
git add Formula/signed-tmux.rb
git commit -m "chore: update tmux to latest"
git push origin main
```

### Users Will Auto-Update

When users run `brew update`, they automatically get the latest formula changes:

```bash
brew update          # Syncs tap repository
brew upgrade         # Updates installed packages
```

## Troubleshooting

### Local Tap Issues

```bash
# Remove the local tap
brew untap $(whoami)/proper-binaries

# Re-add with absolute path
brew tap $(whoami)/proper-binaries ~/Developer/Homebrew/proper-binaries-homebrew
```

### GitHub Tap Issues

```bash
# Remove and re-add
brew untap $(whoami)/proper-binaries
brew tap $(whoami)/proper-binaries https://github.com/s-daveb/signed-binaries-homebrew.git

# Verify formula is found
brew tap-info $(whoami)/proper-binaries
```

## Summary

✓ Repository is properly structured for Homebrew tap  
✓ Formula file is in correct location (`Formula/signed-tmux.rb`)  
✓ All metadata is included in formula  
✓ Documentation is comprehensive  
✓ Scripts are POSIX-compliant  

The tap is ready for use locally or on GitHub!
