#!/bin/sh
# generate-formula.sh - Generate Formula/signed-tmux.rb from the stock Homebrew tmux formula.
#
# Usage: generate-formula.sh [stock_tmux_formula.rb] [output_path]
#
# The tmux version is whatever `brew info tmux` reports as stable. The stock
# formula is downloaded from homebrew-core unless a path is given, and must
# reference that version.
#
# Defaults:
#   stock formula: homebrew-core Formula/t/tmux.rb from GitHub
#   output:        Formula/signed-tmux.rb in this repo
#
# The generated formula keeps the stock url, sha256, and dependencies, and adds:
#   - class rename to SignedTmux and a conflicts_with "tmux" declaration
#   - removal of the bottle block (bottles are built without the plist)
#   - an Info.plist written in install, and LDFLAGS pointing the linker at it
#   - a codesign of bin/tmux after make install, using the identity from
#     TMUX_CODESIGN_IDENTITY, or the single valid keychain identity if there is one
#   - an otool check of the __info_plist section in the test block
#
# POSIX compliant shell script - Verified with dash

set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
STOCK_URL="https://raw.githubusercontent.com/Homebrew/homebrew-core/HEAD/Formula/t/tmux.rb"

OUTPUT="${2:-$REPO_DIR/Formula/signed-tmux.rb}"

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/signed-tmux-gen.XXXXXX")
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

if ! command -v brew >/dev/null 2>&1; then
    printf "brew is required to determine the tmux version\n" >&2
    exit 1
fi

LATEST=$(brew info --json=v2 tmux 2>/dev/null | sed -n 's/.*"stable": *"\([^"]*\)".*/\1/p' | head -1)
if [ -z "$LATEST" ]; then
    printf "could not read the stable tmux version from brew info\n" >&2
    exit 1
fi

STOCK_FORMULA="${1:-$TMP_DIR/tmux.rb}"
if [ -z "$1" ]; then
    printf "Downloading homebrew-core tmux formula for %s\n" "$LATEST" >&2
    curl -fsSL -o "$STOCK_FORMULA" "$STOCK_URL"
fi

if [ ! -f "$STOCK_FORMULA" ]; then
    printf "stock formula not found: %s\n" "$STOCK_FORMULA" >&2
    exit 1
fi

if ! grep -q "tmux-${LATEST}.tar.gz" "$STOCK_FORMULA"; then
    printf "stock formula does not match tmux %s reported by brew info\n" "$LATEST" >&2
    exit 1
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

CODESIGN_SNIPPET="$TMP_DIR/codesign.rb"
cat > "$CODESIGN_SNIPPET" <<'EOF'

    identity = ENV.fetch("TMUX_CODESIGN_IDENTITY", "").strip
    if identity.empty?
      found = Utils.safe_popen_read("security", "find-identity", "-p", "codesigning", "-v")
                   .scan(/^\s*\d+\) \h+ "([^"]+)"/).flatten
      if found.size == 1
        identity = found.first
      elsif found.size > 1
        odie "Multiple code-signing identities found. Set TMUX_CODESIGN_IDENTITY to one of:\n  #{found.join("\n  ")}"
      end
    end
    if identity.empty?
      opoo "No code-signing identity; bin/tmux keeps the ad-hoc signature. Set TMUX_CODESIGN_IDENTITY to sign it."
    else
      system "codesign", "--force", "--sign", identity, "--identifier", "com.github.tmux", bin/"tmux"
    end
EOF

mkdir -p "$(dirname "$OUTPUT")"

awk -v install_snippet="$INSTALL_SNIPPET" -v codesign_snippet="$CODESIGN_SNIPPET" '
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
    /^    system "make", "install"$/ {
        print
        while ((getline line < codesign_snippet) > 0) print line
        close(codesign_snippet)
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

TAP_NAME=$(basename "$REPO_DIR")
VERSION=$(sed -n 's#^  url ".*/tmux-\([^/]*\)\.tar\.gz"$#\1#p' "$OUTPUT")
DESC=$(sed -n 's#^  desc "\(.*\)"$#\1#p' "$OUTPUT")
HOMEPAGE=$(sed -n 's#^  homepage "\(.*\)"$#\1#p' "$OUTPUT")
LICENSE=$(sed -n 's#^  license "\(.*\)"$#\1#p' "$OUTPUT")
SOURCE=$(sed -n 's#^  url "\(.*\)"$#\1#p' "$OUTPUT")
SHA256=$(sed -n 's#^  sha256 "\(.*\)"$#\1#p' "$OUTPUT")
CONFLICTS=$(sed -n 's#^  conflicts_with "\([^"]*\)".*$#\1#p' "$OUTPUT")
DEPS=$(awk '
    /^  on_macos do$/ { in_macos = 1; next }
    in_macos && /^  end$/ { in_macos = 0; next }
    /^  (depends_on|uses_from_macos) "/ || (in_macos && /^    depends_on "/) {
        name = $0
        sub(/^ *(depends_on|uses_from_macos) "/, "", name)
        sub(/".*$/, "", name)
        tags = ""
        if ($0 ~ /:build/) tags = "build"
        if ($0 ~ /^  uses_from_macos/ || in_macos) tags = (tags == "" ? "" : tags ", ") "macOS"
        list = list (list == "" ? "" : ", ") name (tags == "" ? "" : " (" tags ")")
    }
    END { print list }
' "$OUTPUT")
HAS_HEAD=$(grep -c '^  head do$' "$OUTPUT" || true)
HAS_BOTTLE=$(grep -c '^  bottle do$' "$OUTPUT" || true)

printf "\n==> %s: stable %s%s\n" "$TAP_NAME" "$VERSION" "$([ "$HAS_HEAD" -gt 0 ] && printf ', HEAD')"
printf "%s\n" "$DESC"
printf "%s\n" "$HOMEPAGE"
printf "License: %s\n" "$LICENSE"
printf "Source: %s\n" "$SOURCE"
printf "SHA-256: %s\n" "$SHA256"
printf "Dependencies: %s\n" "${DEPS:-none}"
printf "Conflicts: %s\n" "${CONFLICTS:-none}"
if [ "$HAS_BOTTLE" -gt 0 ]; then
    printf "Bottle: present (should not be; the generated formula removes it)\n"
else
    printf "Bottle: none (builds from source)\n"
fi
printf "Info.plist: embedded at link time (__TEXT,__info_plist)\n"
printf "Codesign: TMUX_CODESIGN_IDENTITY, else the single valid keychain identity, else ad-hoc (see scripts/select-codesign-identity.sh)\n"
