#!/bin/sh
# select-codesign-identity.sh - Pick a valid keychain code-signing identity for signed-tmux.
#
# Usage: select-codesign-identity.sh
#
# Lists the valid code-signing identities in the keychain. With one identity it
# prints it. With several and a terminal attached, it asks which to use. The
# chosen name is printed to stdout, so:
#
#   TMUX_CODESIGN_IDENTITY="$(scripts/select-codesign-identity.sh)" brew install --HEAD s-daveb/signed-tmux/signed-tmux
#
# POSIX compliant shell script - Verified with dash

set -e

IDENTITIES=$(security find-identity -p codesigning -v | sed -n 's/^ *[0-9][0-9]*) [0-9A-F][0-9A-F]* "\([^"]*\)".*$/\1/p')

if [ -z "$IDENTITIES" ]; then
    printf "no valid code-signing identities in the keychain\n" >&2
    exit 1
fi

COUNT=$(printf "%s\n" "$IDENTITIES" | wc -l | tr -d ' ')

if [ "$COUNT" -eq 1 ]; then
    printf "%s\n" "$IDENTITIES"
    exit 0
fi

if [ ! -t 0 ] || [ ! -t 2 ]; then
    printf "multiple code-signing identities; choose one and set TMUX_CODESIGN_IDENTITY:\n" >&2
    printf "%s\n" "$IDENTITIES" | sed 's/^/  /' >&2
    exit 1
fi

printf "Code-signing identities:\n" >&2
printf "%s\n" "$IDENTITIES" | awk '{ printf "  %d) %s\n", NR, $0 }' >&2
printf "Select [1-%s]: " "$COUNT" >&2
read -r CHOICE

case "$CHOICE" in
    ''|*[!0-9]*)
        printf "invalid selection\n" >&2
        exit 1
        ;;
esac

if [ "$CHOICE" -lt 1 ] || [ "$CHOICE" -gt "$COUNT" ]; then
    printf "invalid selection\n" >&2
    exit 1
fi

printf "%s\n" "$IDENTITIES" | sed -n "${CHOICE}p"
