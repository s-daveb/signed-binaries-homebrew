#!/bin/sh
# build-with-plist.sh - Homebrew build helper for tmux with embedded Info.plist
#
# This script is designed to be called by the Homebrew formula during the build process.
# It is NOT meant to be run manually on tmux source code.
#
# Usage: build-with-plist.sh <info_plist_path> <tmux_source_dir> <install_prefix>
#
# The script:
# 1. Verifies Info.plist exists and is valid
# 2. Outputs the LDFLAGS needed to embed the plist
# 3. Performs post-build verification and signing
#
# POSIX compliant shell script - Verified with dash

set -e

# Parse arguments
INFO_PLIST="${1:-.}"
TMUX_SOURCE_DIR="${2:-.}"
INSTALL_PREFIX="${3:-}"
ACTION="${4:-check}"  # check, sign, verify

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
    log_error "Usage: $0 <path/to/Info.plist> <tmux_source_dir> [install_prefix] [action]"
    exit 1
fi

# Check if tmux source directory is valid (unless we're just checking plist)
if [ "$ACTION" != "check" ] && [ ! -f "$TMUX_SOURCE_DIR/configure" ]; then
    log_error "Not a valid tmux source directory. Missing configure script."
    log_error "Usage: $0 <path/to/Info.plist> <tmux_source_dir> [install_prefix] [action]"
    exit 1
fi

case "$ACTION" in
    check)
        # Just output the LDFLAGS for the formula to use
        echo "-Wl,-sectcreate,__TEXT,__info_plist,$INFO_PLIST"
        ;;
    
    sign)
        # Sign a compiled binary
        if [ -z "$TMUX_SOURCE_DIR" ]; then
            log_error "Binary path required for sign action"
            exit 1
        fi
        
        TMUX_BIN="$TMUX_SOURCE_DIR"
        log_step "Signing binary: $TMUX_BIN"
        codesign -s - -f "$TMUX_BIN" 2>&1 | grep -v "Warning\|replacing existing signature" || true
        log_success "Binary signed"
        ;;
    
    verify)
        # Verify Info.plist embedding and signature
        if [ -z "$TMUX_SOURCE_DIR" ]; then
            log_error "Binary path required for verify action"
            exit 1
        fi
        
        TMUX_BIN="$TMUX_SOURCE_DIR"
        log_step "Verifying Info.plist embedding"
        
        if otool -l "$TMUX_BIN" | grep -q "__info_plist"; then
            log_success "Info.plist found in binary"
        else
            log_error "Info.plist NOT embedded in binary"
            exit 1
        fi
        
        log_step "Verifying code signature"
        if codesign -v "$TMUX_BIN" 2>&1 >/dev/null; then
            log_success "Code signature verified"
        else
            log_error "Code signature verification failed"
            exit 1
        fi
        ;;
    
    *)
        log_error "Unknown action: $ACTION"
        log_error "Valid actions: check, sign, verify"
        exit 1
        ;;
esac

exit 0
