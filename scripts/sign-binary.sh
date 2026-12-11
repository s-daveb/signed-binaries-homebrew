#!/bin/sh
# sign-binary.sh - Re-sign an existing tmux binary with an ad-hoc certificate
# POSIX compliant shell script

set -e

TMUX_PATH="${1:-.}"

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_step() {
    printf "\n${YELLOW}=== %s ===${NC}\n" "$1"
}

log_success() {
    printf "${GREEN}✓ %s${NC}\n" "$1"
}

log_error() {
    printf "${RED}✗ %s${NC}\n" "$1"
}

# Determine tmux path
if [ -d "$TMUX_PATH" ]; then
    TMUX_BINARY="$TMUX_PATH/tmux"
elif [ -x "$TMUX_PATH" ]; then
    TMUX_BINARY="$TMUX_PATH"
else
    TMUX_BINARY=$(which tmux 2>/dev/null || echo "")
fi

if [ -z "$TMUX_BINARY" ] || [ ! -x "$TMUX_BINARY" ]; then
    log_error "tmux binary not found at $TMUX_PATH"
    exit 1
fi

log_step "Signing tmux binary: $TMUX_BINARY"

# Check if the binary is writable
if [ ! -w "$TMUX_BINARY" ]; then
    log_error "Binary is not writable. Try running with sudo:"
    printf "  sudo %s %s\n" "$0" "$TMUX_BINARY"
    exit 1
fi

# Remove existing signature if present
log_step "Checking for existing signatures"
if codesign -v "$TMUX_BINARY" 2>&1 | grep -q "valid on disk"; then
    log_step "Removing existing signature"
    codesign --remove-signature "$TMUX_BINARY" 2>/dev/null || true
    log_success "Existing signature removed"
fi

# Apply new ad-hoc signature
log_step "Applying new ad-hoc code signature"
codesign -s - -f "$TMUX_BINARY" 2>&1 | grep -v "Warning\|replacing existing signature" || true
log_success "Binary signed"

# Verify the signature
log_step "Verifying code signature"
if codesign -v "$TMUX_BINARY" 2>&1 >/dev/null; then
    log_success "Code signature verification passed"
else
    log_error "Code signature verification failed"
    exit 1
fi

printf "\n${GREEN}✓ SUCCESS! Binary has been signed${NC}\n"
printf "\nTo use the signed binary:\n"
printf "  sudo cp %s /opt/homebrew/bin/tmux\n" "$TMUX_BINARY"
printf "\nThen restart tmux server:\n"
printf "  tmux kill-server\n"
printf "  tmux new -s test\n"
