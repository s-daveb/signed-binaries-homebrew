#!/bin/sh
# build-with-plist.sh - Build tmux with embedded Info.plist for local network access
# POSIX compliant shell script
# Verified with dash

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
INFO_PLIST="$PROJECT_ROOT/Info.plist"
TMUX_BINARY="./tmux"

# Color codes for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Helper functions
log_step() {
    printf "\n${YELLOW}=== %s ===${NC}\n" "$1"
}

log_success() {
    printf "${GREEN}✓ %s${NC}\n" "$1"
}

log_error() {
    printf "${RED}✗ %s${NC}\n" "$1"
}

# Verify Info.plist exists
if [ ! -f "$INFO_PLIST" ]; then
    log_error "Info.plist not found at $INFO_PLIST"
    exit 1
fi

# Check if we're in the tmux source directory, or find it
if [ ! -f "configure" ] && [ ! -f "Makefile" ]; then
    # Try to find tmux source in common locations
    if [ -d "../tmux-"* ]; then
        TMUX_DIR=$(ls -d ../tmux-* 2>/dev/null | head -1)
        if [ -n "$TMUX_DIR" ] && [ -f "$TMUX_DIR/configure" ]; then
            cd "$TMUX_DIR"
            log_step "Found tmux source directory: $TMUX_DIR"
        else
            log_error "Not in tmux source directory. Need configure and/or Makefile present."
            log_error "Usage: cd /path/to/tmux-source && $SCRIPT_DIR/build-with-plist.sh"
            exit 1
        fi
    else
        log_error "Not in tmux source directory. Need configure and/or Makefile present."
        log_error "Usage: cd /path/to/tmux-source && $SCRIPT_DIR/build-with-plist.sh"
        exit 1
    fi
fi

log_step "Building tmux with embedded Info.plist"

# Clean previous build
log_step "Cleaning previous build"
if [ -f "Makefile" ]; then
    make clean 2>/dev/null || true
fi
log_success "Cleaned"

# Configure with Info.plist linker flag
log_step "Configuring with Info.plist linker flags"
if [ -f "configure" ]; then
    ./configure --disable-utf8proc \
        LDFLAGS="-Wl,-sectcreate,__TEXT,__info_plist,$INFO_PLIST"
else
    log_error "configure script not found"
    exit 1
fi
log_success "Configuration complete"

# Build
log_step "Compiling tmux"
make
log_success "Build complete"

# Verify Info.plist is embedded
log_step "Verifying Info.plist embedding"
if otool -l "$TMUX_BINARY" | grep -q "__info_plist"; then
    log_success "Info.plist found in binary!"
    
    # Try to extract and display it
    if command -v segedit >/dev/null 2>&1; then
        segedit "$TMUX_BINARY" -extract __TEXT __info_plist /tmp/tmux-plist-extracted.txt 2>/dev/null || true
        if [ -f /tmp/tmux-plist-extracted.txt ]; then
            printf "\nEmbedded Info.plist content:\n"
            cat /tmp/tmux-plist-extracted.txt
            rm -f /tmp/tmux-plist-extracted.txt
        fi
    fi
else
    log_error "Info.plist NOT embedded in binary"
    exit 1
fi

# Sign the binary
log_step "Signing binary with ad-hoc certificate"
codesign -s - -f "$TMUX_BINARY" 2>&1 | grep -v "Warning\|replacing existing signature" || true
log_success "Binary signed"

# Verify signature
log_step "Verifying code signature"
if codesign -v "$TMUX_BINARY" 2>&1; then
    log_success "Signature verification passed"
else
    log_error "Signature verification failed"
    exit 1
fi

printf "\n${GREEN}✓ SUCCESS! tmux rebuilt with Info.plist and signed${NC}\n"
printf "\nBinary location: $(pwd)/$TMUX_BINARY\n"
printf "\nTo use the new tmux:\n"
printf "  sudo cp $TMUX_BINARY /usr/local/bin/tmux\n"
printf "  # or if using Homebrew:\n"
printf "  sudo cp $TMUX_BINARY /opt/homebrew/bin/tmux\n"
printf "\nThen restart the tmux server:\n"
printf "  tmux kill-server\n"
printf "  tmux new -s test\n"
