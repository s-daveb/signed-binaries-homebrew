# Package definition for signed-tmux. Sourced by scripts/generate-formula.sh.

PKG_BREW_NAME=tmux
PKG_CORE_PATH=Formula/t/tmux.rb
PKG_FORMULA=signed-tmux
PKG_CLASS=Tmux
PKG_SIGNED_CLASS=SignedTmux
PKG_DESC="Terminal multiplexer with an embedded Info.plist for macOS local network access"
PKG_CONFLICTS=tmux
PKG_CONFLICTS_REASON="both install a tmux binary to the same location"
PKG_PLIST_ID=com.github.tmux
PKG_PLIST_NAME=tmux
PKG_PLIST_USAGE="tmux needs access to the local network to manage terminal sessions and allow child processes to communicate with local services."
PKG_BINARIES="tmux"

PKG_CONFLICTS_ANCHOR='^  # runs a server as a test$'
PKG_INSTALL_ANCHOR='^  def install$'
PKG_CODESIGN_ANCHOR='^    system "make", "install"$'
PKG_TEST_ANCHOR='^    system bin/"tmux", "-V"$'
