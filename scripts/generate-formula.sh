#!/bin/sh
# generate-formula.sh - Generate Formula/signed-tmux.rb from the stock Homebrew tmux formula.
#
# Usage: generate-formula.sh [stock_tmux_formula.rb] [output_path]
#
# Defaults:
#   stock formula: ${HOMEBREW_PREFIX:-/opt/homebrew}/opt/tmux/.brew/tmux.rb
#                  (the formula copy Homebrew keeps inside the installed tmux keg)
#   output:        Formula/signed-tmux.rb in this repo
#
# The generated formula keeps the stock url, sha256, and dependencies, and adds:
#   - class rename to SignedTmux and a conflicts_with "tmux" declaration
#   - removal of the bottle block (bottles are built without the plist)
#   - an Info.plist written in install, and LDFLAGS pointing the linker at it
#   - an otool check of the __info_plist section in the test block
#
# POSIX compliant shell script - Verified with dash

set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
BREW_PREFIX="${HOMEBREW_PREFIX:-/opt/homebrew}"
STOCK_URL="https://raw.githubusercontent.com/Homebrew/homebrew-core/HEAD/Formula/t/tmux.rb"

OUTPUT="${2:-$REPO_DIR/Formula/signed-tmux.rb}"

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/signed-tmux-gen.XXXXXX")
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

LATEST=""
if command -v brew >/dev/null 2>&1; then
    LATEST=$(brew info --json=v2 tmux 2>/dev/null | sed -n 's/.*"stable": *"\([^"]*\)".*/\1/p' | head -1)
fi

STOCK_FORMULA="${1:-$BREW_PREFIX/opt/tmux/.brew/tmux.rb}"
if [ -z "$1" ] && [ -f "$STOCK_FORMULA" ] && { [ -z "$LATEST" ] || grep -q "tmux-${LATEST}.tar.gz" "$STOCK_FORMULA"; }; then
    :
else
    STOCK_FORMULA="$TMP_DIR/tmux.rb"
    printf "Using homebrew-core formula from GitHub\n" >&2
    curl -fsSL -o "$STOCK_FORMULA" "$STOCK_URL"
    if [ -n "$LATEST" ] && ! grep -q "tmux-${LATEST}.tar.gz" "$STOCK_FORMULA"; then
        printf "downloaded formula does not match latest stable tmux %s\n" "$LATEST" >&2
        exit 1
    fi
fi

INSTALL_SNIPPET="$TMP_DIR/install.rb"
cat > "$INSTALL_SNIPPET" <<'EOF'
    (buildpath/"Info.plist").write <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
          <key>CFBundleIdentifier</key>
          <string>com.github.tmux</string>
          <key>CFBundleName</key>
          <string>tmux</string>
          <key>CFBundleVersion</key>
          <string>#{version}</string>
          <key>CFBundlePackageType</key>
          <string>APPL</string>
          <key>NSLocalNetworkUsageDescription</key>
          <string>tmux needs access to the local network to manage terminal sessions and allow child processes to communicate with local services.</string>
      </dict>
      </plist>
    XML

    ENV.append "LDFLAGS", "-Wl,-sectcreate,__TEXT,__info_plist,#{buildpath}/Info.plist"

EOF

mkdir -p "$(dirname "$OUTPUT")"

awk -v install_snippet="$INSTALL_SNIPPET" '
    /^class Tmux < Formula$/ {
        print "class SignedTmux < Formula"
        next
    }
    /^  desc "/ {
        print "  desc \"Terminal multiplexer with an embedded Info.plist for macOS local network access\""
        next
    }
    /^  bottle do$/ { skipping = 1; next }
    skipping {
        if ($0 ~ /^  end$/) { skipping = 0; after_bottle = 1 }
        next
    }
    after_bottle && /^$/ { after_bottle = 0; next }
    /^  # runs a server as a test$/ {
        print "  conflicts_with \"tmux\", because: \"both install a tmux binary to the same location\""
        print ""
        print
        next
    }
    /^  def install$/ {
        print
        while ((getline line < install_snippet) > 0) print line
        close(install_snippet)
        next
    }
    /^    system bin\/"tmux", "-V"$/ {
        print
        print "    assert_match \"__info_plist\", shell_output(\"otool -l #{bin}/tmux\")"
        next
    }
    { print }
' "$STOCK_FORMULA" > "$OUTPUT"

if command -v ruby >/dev/null 2>&1; then
    ruby -c "$OUTPUT" >/dev/null
fi

printf "Generated %s from %s\n" "$OUTPUT" "$STOCK_FORMULA"
