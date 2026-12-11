# Package definition for signed-mosh. Sourced by scripts/generate-formula.sh.

PKG_BREW_NAME=mosh
PKG_CORE_PATH=Formula/m/mosh.rb
PKG_FORMULA=signed-mosh
PKG_CLASS=Mosh
PKG_SIGNED_CLASS=SignedMosh
PKG_DESC="Remote terminal with an embedded Info.plist for macOS local network access"
PKG_CONFLICTS=mosh
PKG_CONFLICTS_REASON="both install mosh binaries to the same location"
PKG_PLIST_ID=org.mosh.mosh
PKG_PLIST_NAME=mosh
PKG_PLIST_USAGE="mosh needs local network (UDP) access for mosh-server and mosh-client sessions."
PKG_BINARIES="mosh-server mosh-client"

# Share signed-tmux's bundle identifier so mosh inherits the same local network permission.
PKG_SED='s|org\.mosh\.mosh|com.github.tmux|g'

# Stock mosh runs its `make check` tests with tmux. Use signed-tmux instead.
PKG_REPLACE_FROM='depends_on "tmux"'
PKG_REPLACE_TO='depends_on "signed-tmux"'

PKG_CONFLICTS_ANCHOR='^  deny_network_access!$'
PKG_INSTALL_ANCHOR='^  def install$'
PKG_CODESIGN_ANCHOR='^    system "make", "install"$'
PKG_TEST_ANCHOR='^    system bin/"mosh-client", "-c"$'
