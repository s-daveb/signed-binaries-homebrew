#!/bin/sh
# generate-formula.sh - Generate signed Homebrew formulas from stock homebrew-core formulas.
#
# Usage: generate-formula.sh [package|all] [stock_formula.rb] [output_path]
#
# Packages are defined by scripts/packages/<package>.sh. With no arguments, or
# "all", every package is generated. The stock formula and output path arguments
# apply only when a single package is named.
#
# A generated formula:
#   - renames the class and sets the description from its package file
#   - removes the bottle block (bottles are built without the plist)
#   - adds conflicts_with for the stock formula
#   - writes one Info-<binary>.plist per binary in install, each with its own
#     CFBundleIdentifier from PKG_BIN_IDS, and embeds it at link time (LDFLAGS for
#     one binary; with PKG_LINK_PER_BINARY=yes, each binary is relinked alone
#     after make install with its own LDFLAGS section)
#   - after make install, looks up a code-signing identity in the installing
#     user's keychain and codesigns the package's binaries with it. With no
#     identity, it warns and bin/ keeps the linker's signature.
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

cat > "$TMP_DIR/codesign.tpl" <<'EOF'
    if OS.mac?
      output = Utils.safe_popen_read("security", "find-identity", "-p", "codesigning", "-v")
      identities = output.scan(/"([^"]+)"/).flatten
      if identities.empty?
        opoo "No code-signing identity in the keychain; binaries keep the linker signature."
      else
        identity = identities.first
        ohai "Signing with #{identity}"
        { @BIN_IDS@ }.each do |name, id|
          system "codesign", "--force", "--sign", identity, "--identifier", id, bin/name
        end
      end
    end
EOF

cat > "$TMP_DIR/install.tpl" <<'EOF'
    plist_ids = { @BIN_IDS@ }
    plist_ids.each do |bin, id|
      (buildpath/"Info-#{bin}.plist").write <<~XML
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleIdentifier</key>
            <string>#{id}</string>
            <key>CFBundleName</key>
            <string>#{bin}</string>
            <key>CFBundleVersion</key>
            <string>#{version}</string>
            <key>CFBundlePackageType</key>
            <string>APPL</string>
            <key>NSLocalNetworkUsageDescription</key>
            <string>@PLIST_USAGE@</string>
        </dict>
        </plist>
      XML
    end

EOF

cat > "$TMP_DIR/link_global.tpl" <<'EOF'
    plist_ids.each_key do |bin|
      ENV.append "LDFLAGS", "-Wl,-sectcreate,__TEXT,__info_plist,#{buildpath}/Info-#{bin}.plist"
    end

EOF

cat > "$TMP_DIR/relink.tpl" <<'EOF'
    plist_ids.each_key do |bin|
      (buildpath/"src/frontend"/bin).unlink if (buildpath/"src/frontend"/bin).exist?
      plist_flags = "-Wl,-sectcreate,__TEXT,__info_plist,#{buildpath}/Info-#{bin}.plist"
      system "make", "-C", "src/frontend", bin, "LDFLAGS=#{ENV["LDFLAGS"]} #{plist_flags}"
    end
    system "make", "install"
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

    BIN_IDS=$(for ENTRY in $PKG_BIN_IDS; do printf '"%s" => "%s", ' "${ENTRY%%=*}" "${ENTRY#*=}"; done | sed 's/, $//')
    sed -e "s|@BIN_IDS@|$BIN_IDS|" \
        -e "s|@PLIST_USAGE@|$PKG_PLIST_USAGE|" \
        "$TMP_DIR/install.tpl" > "$TMP_DIR/install.rb"

    {
        printf '\n'
        if [ "${PKG_LINK_PER_BINARY:-no}" = yes ]; then
            cat "$TMP_DIR/relink.tpl"
            printf '\n'
        else
            cat "$TMP_DIR/link_global.tpl" >> "$TMP_DIR/install.rb"
        fi
        sed -e "s|@BIN_IDS@|$BIN_IDS|" "$TMP_DIR/codesign.tpl"
    } > "$TMP_DIR/codesign.rb"

    : > "$TMP_DIR/test.rb"
    for ENTRY in $PKG_BIN_IDS; do
        printf '    assert_match "__info_plist", shell_output("otool -l #{bin}/%s")\n' "${ENTRY%%=*}" >> "$TMP_DIR/test.rb"
    done

    OUTPUT="${OUTPUT_ARG:-$REPO_DIR/Formula/$PKG_FORMULA.rb}"
    mkdir -p "$(dirname "$OUTPUT")"

    FINAL="$TMP_DIR/$PKG.out.rb"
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
    ' "$STOCK_FORMULA" > "$FINAL"

    mv "$FINAL" "$OUTPUT"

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
    printf "Binaries: %s (per-binary Info plist embedded at link time, __TEXT,__info_plist)\n" "$(for ENTRY in $PKG_BIN_IDS; do printf '%s ' "${ENTRY%%=*}"; done)"
    printf "Codesign: at install time, first keychain identity (per-binary --identifier from PKG_BIN_IDS); none means linker signature\n"
done
