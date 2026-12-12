class SignedTmux < Formula
  desc "Terminal multiplexer with an embedded Info.plist for macOS local network access"
  homepage "https://tmux.github.io/"
  url "https://github.com/tmux/tmux/releases/download/3.8a/tmux-3.8a.tar.gz"
  sha256 "fabf29af2d69e2760f3d07aed912f281907290a25ec4459e31e4b8cff154d0c9"
  license "ISC"
  compatibility_version 1

  livecheck do
    url :stable
    regex(/v?(\d+(?:\.\d+)+[a-z]?)/i)
    strategy :github_latest
  end

  head do
    url "https://github.com/tmux/tmux.git", branch: "master"

    depends_on "autoconf" => :build
    depends_on "automake" => :build
    depends_on "libtool" => :build
  end

  depends_on "pkgconf" => :build
  depends_on "libevent"
  depends_on "ncurses"
  depends_on "utf8proc"

  uses_from_macos "bison" => :build # for yacc

  on_macos do
    # https://github.com/tmux/tmux/blob/62044f02dff22d304da78ac81b69afcf84872ac7/CHANGES#L169-L170
    # https://github.com/tmux/tmux/issues/5385
    depends_on "jemalloc"
  end

  conflicts_with "tmux", because: "both install a tmux binary to the same location"

  # runs a server as a test
  allow_network_access! :test

  def install
    plist_ids = { "tmux" => "com.github.tmux" }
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
            <string>tmux needs access to the local network to manage terminal sessions and allow child processes to communicate with local services.</string>
        </dict>
        </plist>
      XML
    end

    plist_ids.each_key do |bin|
      ENV.append "LDFLAGS", "-Wl,-sectcreate,__TEXT,__info_plist,#{buildpath}/Info-#{bin}.plist"
    end

    system "sh", "autogen.sh" if build.head?

    args = %W[
      --enable-sixel
      --sysconfdir=#{etc}
      --enable-utf8proc
    ]

    # tmux finds the `tmux-256color` terminfo provided by our ncurses
    # and uses that as the default `TERM`, but this causes issues for
    # tools that link with the very old ncurses provided by macOS.
    # https://github.com/Homebrew/homebrew-core/issues/102748
    args << "--with-TERM=screen-256color" if OS.mac? && MacOS.version < :sonoma

    system "./configure", *args, *std_configure_args
    system "make", "install"

    if OS.mac?
      output = Utils.safe_popen_read("security", "find-identity", "-p", "codesigning", "-v")
      identities = output.scan(/"([^"]+)"/).flatten
      if identities.empty?
        opoo "No code-signing identity in the keychain; binaries keep the linker signature."
      else
        identity = identities.first
        ohai "Signing with #{identity}"
        { "tmux" => "com.github.tmux" }.each do |name, id|
          system "codesign", "--force", "--sign", identity, "--identifier", id, bin/name
        end
      end
    end

    pkgshare.install "example_tmux.conf"
  end

  def caveats
    <<~EOS
      Example configuration has been installed to:
        #{opt_pkgshare}
    EOS
  end

  test do
    system bin/"tmux", "-V"
    assert_match "__info_plist", shell_output("otool -l #{bin}/tmux")

    require "pty"

    socket = testpath/tap.user
    PTY.spawn bin/"tmux", "-S", socket, "-f", File::NULL
    sleep 10

    assert_path_exists socket
    assert_predicate socket, :socket?
    assert_equal "no server running on #{socket}", shell_output("#{bin}/tmux -S#{socket} list-sessions 2>&1", 1).chomp
  end
end
