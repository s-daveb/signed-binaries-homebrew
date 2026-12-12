class SignedMosh < Formula
  desc "Remote terminal with an embedded Info.plist for macOS local network access"
  homepage "https://mosh.org"
  url "https://github.com/mobile-shell/mosh/releases/download/mosh-1.4.0/mosh-1.4.0.tar.gz"
  sha256 "872e4b134e5df29c8933dff12350785054d2fd2839b5ae6b5587b14db1465ddd"
  license "GPL-3.0-or-later"
  revision 43

  head do
    url "https://github.com/mobile-shell/mosh.git", branch: "master"

    depends_on "autoconf" => :build
    depends_on "automake" => :build
  end

  depends_on "pkgconf" => :build
  depends_on "protobuf"

  uses_from_macos "ncurses"

  on_macos do
    depends_on "signed-tmux" => :build # for `make check`
  end

  on_linux do
    depends_on "openssl@4" # Uses CommonCrypto on macOS
    depends_on "zlib-ng-compat"
  end

  conflicts_with "mosh", because: "both install mosh binaries to the same location"

  deny_network_access!

  def install
    plist_ids = { "mosh-server" => "org.mosh.mosh-server", "mosh-client" => "org.mosh.mosh-client" }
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
            <string>mosh needs local network (UDP) access for mosh-server and mosh-client sessions.</string>
        </dict>
        </plist>
      XML
    end

    # https://github.com/protocolbuffers/protobuf/issues/9947
    ENV.append_to_cflags "-DNDEBUG"
    # Avoid over-linkage to `abseil`.
    ENV.append "LDFLAGS", "-Wl,-dead_strip_dylibs" if OS.mac?

    # teach mosh to locate mosh-client without referring
    # PATH to support launching outside shell e.g. via launcher
    inreplace "scripts/mosh.pl", "'mosh-client", "'#{bin}/mosh-client"

    if build.head?
      # Prevent mosh from reporting `-dirty` in the version string.
      inreplace "Makefile.am", "--dirty", "--dirty=-Homebrew"
      system "./autogen.sh"
    elsif version <= "1.4.0" # remove `elsif` block and `else` at version bump.
      # Keep C++ standard in sync with abseil.rb.
      # Use `gnu++17` since Mosh allows use of GNU extensions (-std=gnu++11).
      ENV.append "CXXFLAGS", "-std=gnu++17"
    else # Remove `else` block at version bump.
      odie "Install method needs updating!"
    end

    # `configure` does not recognise `--disable-debug` in `std_configure_args`.
    system "./configure", "--prefix=#{prefix}", "--enable-completion", "--disable-silent-rules"
    system "make", "install"

    plist_ids.each_key do |bin|
      (buildpath/"src/frontend"/bin).unlink if (buildpath/"src/frontend"/bin).exist?
      plist_flags = "-Wl,-sectcreate,__TEXT,__info_plist,#{buildpath}/Info-#{bin}.plist"
      system "make", "-C", "src/frontend", bin, "LDFLAGS=#{ENV["LDFLAGS"]} #{plist_flags}"
    end
    system "make", "install"

    if OS.mac?
      output = Utils.safe_popen_read("security", "find-identity", "-p", "codesigning", "-v")
      identities = output.scan(/"([^"]+)"/).flatten
      if identities.empty?
        opoo "No code-signing identity in the keychain; binaries keep the linker signature."
      else
        identity = identities.first
        ohai "Signing with #{identity}"
        { "mosh-server" => "org.mosh.mosh-server", "mosh-client" => "org.mosh.mosh-client" }.each do |name, id|
          system "codesign", "--force", "--sign", identity, "--identifier", id, bin/name
        end
      end
    end
  end

  test do
    system bin/"mosh-client", "-c"
    assert_match "__info_plist", shell_output("otool -l #{bin}/mosh-server")
    assert_match "__info_plist", shell_output("otool -l #{bin}/mosh-client")
  end
end
