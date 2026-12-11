#!/bin/sh
# generate-formula.sh - Generate signed Homebrew formulas from stock homebrew-core formulas.
#
# Usage: generate-formula.sh [package|all] [stock_formula.rb] [output_path]
#
# Packages are defined by scripts/packages/<package>.sh. With no arguments, or
# "all", every package is generated. The stock formula and output path arguments
# apply only when a single package is named.
#
# Environment:
#   CODESIGN_IDENTITY  Code-signing identity written into the generated formula.
#                      If unset and more than one valid identity is in the
#                      keychain, select-codesign-identity.sh picks one. If there
#                      is no identity, the formula is not signed and bin/ keeps
#                      the linker's signature.
#
# A generated formula:
#   - renames the class and sets the description from its package file
#   - removes the bottle block (bottles are built without the plist)
#   - adds conflicts_with for the stock formula
#   - writes an Info.plist in install and points LDFLAGS at it
#   - codesigns the package's binaries after make install, only with an identity
#   - checks the __info_plist section with otool in the test block
#
# POSIX compliant shell script - Verified with dash

set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
PACKAGE_DIR="$SCRIPT_DIR/packages"
AVAILABLE=$(for f in "$PACKAGE_DIR"/*.sh; do basename "$f" .sh; done | tr '\n' ' ')

TARGET="${1:-all}"
STOCK_ARG="${2:-}"
OUTPUT_ARG="${3:-}"

if [ "$TARGET" = all ]; then
    if [ -n "$STOCK_ARG" ] || [ -n "$OUTPUT_ARG" ]; then
        printf "stock formula and output paths need a single package\n" >&2
        exit 1
    fi
    PACKAGES=$AVAILABLE
elif [ -f "$PACKAGE_DIR/$TARGET.sh" ]; then
    PACKAGES=$TARGET
else
    printf "unknown package: %s (available: %s)\n" "$TARGET" "$AVAILABLE" >&2
    exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
    printf "brew is required to determine the stable versions\n" >&2
    exit 1
fi

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/signed-formula-gen.XXXXXX")
trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

if [ -z "${CODESIGN_IDENTITY:-}" ]; then
    IDENTITY_COUNT=$(security find-identity -p codesigning -v 2>/dev/null | grep -c '^ *[0-9][0-9]*) ' || true)
    if [ "$IDENTITY_COUNT" -gt 1 ]; then
        printf "Multiple code-signing identities; choosing one (set CODESIGN_IDENTITY to skip)\n" >&2
        CODESIGN_IDENTITY=$("$SCRIPT_DIR/select-codesign-identity.sh") || exit 1
    fi
fi
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:-}"

cat > "$TMP_DIR/install.tpl" <<'EOF'
    (buildpath/"Info.plist").write <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
          <key>CFBundleIdentifier</key>
          <string>@PLIST_ID@</string>
          <key>CFBundleName</key>
          <string>@PLIST_NAME@</string>
          <key>CFBundleVersion</key>
          <string>#{version}</string>
          <key>CFBundlePackageType</key>
          <string>APPL</string>
          <key>NSLocalNetworkUsageDescription</key>
          <string>@PLIST_USAGE@</string>
      </dict>
      </plist>
    XML

    ENV.append "LDFLAGS", "-Wl,-sectcreate,__TEXT,__info_plist,#{buildpath}/Info.plist"

EOF

for PKG in $PACKAGES; do
    . "$PACKAGE_DIR/$PKG.sh"

    LATEST=$(brew info --json=v2 "$PKG_BREW_NAME" 2>/dev/null | sed -n 's/.*"stable": *"\([^"]*\)".*/\1/p' | head -1)
    if [ -z "$LATEST" ]; then
        printf "could not read the stable %s version from brew info\n" "$PKG_BREW_NAME" >&2
        exit 1
    fi

    STOCK_FORMULA="${STOCK_ARG:-$TMP_DIR/$PKG.rb}"
    if [ -z "$STOCK_ARG" ]; then
        printf "Downloading homebrew-core %s formula for %s\n" "$PKG_BREW_NAME" "$LATEST" >&2
        curl -fsSL -o "$STOCK_FORMULA" "https://raw.githubusercontent.com/Homebrew/homebrew-core/HEAD/$PKG_CORE_PATH"
    fi

    if [ ! -f "$STOCK_FORMULA" ]; then
        printf "stock formula not found: %s\n" "$STOCK_FORMULA" >&2
        exit 1
    fi

    if ! grep -q "${PKG_BREW_NAME}-${LATEST}.tar.gz" "$STOCK_FORMULA"; then
        printf "stock formula does not match %s %s reported by brew info\n" "$PKG_BREW_NAME" "$LATEST" >&2
        exit 1
    fi

    sed -e "s|@PLIST_ID@|$PKG_PLIST_ID|" \
        -e "s|@PLIST_NAME@|$PKG_PLIST_NAME|" \
        -e "s|@PLIST_USAGE@|$PKG_PLIST_USAGE|" \
        "$TMP_DIR/install.tpl" > "$TMP_DIR/install.rb"

    : > "$TMP_DIR/codesign.rb"
    if [ -n "$CODESIGN_IDENTITY" ]; then
        ESCAPED_IDENTITY=$(printf '%s' "$CODESIGN_IDENTITY" | sed 's/[\\"]/\\&/g')
        {
            printf '\n'
            for BIN in $PKG_BINARIES; do
                printf '    system "codesign", "--force", "--sign", "%s", "--identifier", "%s", bin/"%s"\n' "$ESCAPED_IDENTITY" "$PKG_PLIST_ID" "$BIN"
            done
        } > "$TMP_DIR/codesign.rb"
    fi

    : > "$TMP_DIR/test.rb"
    for BIN in $PKG_BINARIES; do
        printf '    assert_match "__info_plist", shell_output("otool -l #{bin}/%s")\n' "$BIN" >> "$TMP_DIR/test.rb"
    done

    OUTPUT="${OUTPUT_ARG:-$REPO_DIR/Formula/$PKG_FORMULA.rb}"
    mkdir -p "$(dirname "$OUTPUT")"

    awk \
        -v cls="$PKG_CLASS" \
        -v signed="$PKG_SIGNED_CLASS" \
        -v desc="$PKG_DESC" \
        -v conflicts_line="  conflicts_with \"$PKG_CONFLICTS\", because: \"$PKG_CONFLICTS_REASON\"" \
        -v conflicts_anchor="$PKG_CONFLICTS_ANCHOR" \
        -v install_anchor="$PKG_INSTALL_ANCHOR" \
        -v codesign_anchor="$PKG_CODESIGN_ANCHOR" \
        -v test_anchor="$PKG_TEST_ANCHOR" \
        -v replace_from="${PKG_REPLACE_FROM:-}" \
        -v replace_to="${PKG_REPLACE_TO:-}" \
        -v install_snippet="$TMP_DIR/install.rb" \
        -v codesign_snippet="$TMP_DIR/codesign.rb" \
        -v test_snippet="$TMP_DIR/test.rb" '
        function copy(file,   line) {
            while ((getline line < file) > 0) print line
            close(file)
        }
        replace_from != "" && $0 ~ replace_from { sub(replace_from, replace_to) }
        $0 == "class " cls " < Formula" { print "class " signed " < Formula"; next }
        /^  desc "/ { print "  desc \"" desc "\""; next }
        /^  bottle do$/ { skipping = 1; next }
        skipping {
            if ($0 ~ /^  end$/) { skipping = 0; after_bottle = 1 }
            next
        }
        after_bottle && /^$/ { after_bottle = 0; next }

        $0 ~ conflicts_anchor { print conflicts_line; print ""; print; next }
        $0 ~ install_anchor { print; copy(install_snippet); next }
        $0 ~ codesign_anchor { print; copy(codesign_snippet); next }
        $0 ~ test_anchor { print; copy(test_snippet); next }
        { print }
    ' "$STOCK_FORMULA" > "$OUTPUT"

    if command -v ruby >/dev/null 2>&1; then
        ruby -c "$OUTPUT" >/dev/null
    fi

    printf "Generated %s from %s\n" "$OUTPUT" "$STOCK_FORMULA"

    VERSION=$(sed -n 's#^  url ".*/[^/]*-\([^/]*\)\.tar\.gz"$#\1#p' "$OUTPUT")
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

    printf "\n==> %s: stable %s%s\n" "$PKG_FORMULA" "$VERSION" "$([ "$HAS_HEAD" -gt 0 ] && printf ', HEAD')"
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
    printf "Binaries: %s (Info.plist embedded at link time, __TEXT,__info_plist)\n" "$PKG_BINARIES"
    if [ -n "$CODESIGN_IDENTITY" ]; then
        printf "Codesign: \"%s\" (--identifier %s)\n" "$CODESIGN_IDENTITY" "$PKG_PLIST_ID"
    else
        printf "Codesign: none (binaries keep the linker signature; set CODESIGN_IDENTITY to sign)\n"
    fi
done
