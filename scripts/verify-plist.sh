#!/bin/sh
# verify-plist.sh - Verify that tmux binary has embedded Info.plist and proper code signature
# POSIX compliant shell script

set -e

TMUX_PATH="${1:-.}"

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_section() {
    printf "\n${BLUE}%s${NC}\n" "$1"
    printf "%s\n" "$(printf '%.0s-' $(seq 1 ${#1}))"
}

log_success() {
    printf "${GREEN}✓${NC} %s\n" "$1"
}

log_error() {
    printf "${RED}✗${NC} %s\n" "$1"
}

log_info() {
    printf "${YELLOW}ℹ${NC} %s\n" "$1"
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

log_section "Verification Report for: $TMUX_BINARY"

# 1. Check if binary exists and is executable
log_info "Binary Info"
if [ -x "$TMUX_BINARY" ]; then
    log_success "Binary is executable"
    printf "  Path: %s\n" "$TMUX_BINARY"
    printf "  Size: $(du -h "$TMUX_BINARY" | awk '{print $1}') bytes\n"
else
    log_error "Binary is not executable"
    exit 1
fi

# 2. Check for __info_plist section
log_section "Info.plist Embedding Check"
if otool -l "$TMUX_BINARY" | grep -q "sectname __info_plist"; then
    log_success "Info.plist section found in binary"
    
    # Show details
    printf "\n${YELLOW}Section Details:${NC}\n"
    otool -l "$TMUX_BINARY" | grep -A 10 "sectname __info_plist" | head -12
    
    # Try to extract and display content
    if command -v segedit >/dev/null 2>&1; then
        TEMP_PLIST="/tmp/tmux-verify-plist-$$.txt"
        if segedit "$TMUX_BINARY" -extract __TEXT __info_plist "$TEMP_PLIST" 2>/dev/null; then
            if [ -f "$TEMP_PLIST" ]; then
                printf "\n${YELLOW}Extracted Info.plist Content:${NC}\n"
                cat "$TEMP_PLIST"
                rm -f "$TEMP_PLIST"
            fi
        fi
    else
        log_info "segedit not available; cannot extract plist content"
    fi
else
    log_error "Info.plist section NOT found in binary"
    printf "\nUse 'otool -l %s | grep sectname' to see available sections\n" "$TMUX_BINARY"
    exit 1
fi

# 3. Check code signature
log_section "Code Signature Verification"
if codesign -v "$TMUX_BINARY" 2>&1 >/dev/null; then
    log_success "Valid code signature detected"
    
    printf "\n${YELLOW}Signature Details:${NC}\n"
    codesign -dvvv "$TMUX_BINARY" 2>&1 | head -15 || true
else
    log_error "Invalid or missing code signature"
fi

# 4. Additional binary info
log_section "Binary Architecture"
if command -v file >/dev/null 2>&1; then
    file "$TMUX_BINARY"
fi

# 5. Summary
log_section "Summary"
PLIST_PRESENT=0
if otool -l "$TMUX_BINARY" | grep -q "sectname __info_plist"; then
    PLIST_PRESENT=1
fi

SIGNED=0
if codesign -v "$TMUX_BINARY" 2>&1 >/dev/null; then
    SIGNED=1
fi

printf "\nConfiguration Status:\n"
[ $PLIST_PRESENT -eq 1 ] && log_success "Info.plist embedded" || log_error "Info.plist NOT embedded"
[ $SIGNED -eq 1 ] && log_success "Code signature valid" || log_error "Code signature invalid"

if [ $PLIST_PRESENT -eq 1 ] && [ $SIGNED -eq 1 ]; then
    printf "\n${GREEN}✓ All verifications passed!${NC}\n"
    exit 0
else
    printf "\n${RED}✗ Some verifications failed${NC}\n"
    exit 1
fi
