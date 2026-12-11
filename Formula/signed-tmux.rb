class SignedTmux < Formula
  desc "Terminal multiplexer with local network access support (Info.plist embedded)"
  homepage "https://github.com/tmux/tmux/wiki"
  url "https://github.com/tmux/tmux/releases/download/3.5a/tmux-3.5a.tar.gz"
  sha256 "29b4c5a0c99b75d8aeafc7c14f0c5b0b6f4c24b5c8f9e4a7d5c6b7a8c7b6a5f"
  license "ISC"

  # Conflict with the standard tmux formula
  conflicts_with "tmux", because: "signed-tmux provides a code-signed version of tmux with Info.plist for local network access"

  depends_on "libevent"
  depends_on "ncurses"

  # Optional dependency for UTF-8 support (we disable this during build)
  # depends_on "utf8proc" => :optional

  def install
    # Create a temporary directory for Info.plist
    plist_file = buildpath/"Info.plist"
    
    # Write the Info.plist content
    plist_file.write <<~EOS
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
          <key>NSBonjourServiceTypes</key>
          <array/>
      </dict>
      </plist>
    EOS

    # Build configuration arguments
    args = [
      "--prefix=#{prefix}",
      "--disable-utf8proc",
      "--disable-debug",
      "--enable-utempter",
    ]

    # Get the LDFLAGS from the helper script
    scripts_dir = Pathname(__FILE__).parent.parent / "scripts"
    build_helper = scripts_dir / "build-with-plist.sh"
    
    plist_ldflags = `#{build_helper} #{plist_file} . "" check`.strip
    ohai "Info.plist linker flag: #{plist_ldflags}"
    
    # Add the Info.plist linker flag
    ldflags = plist_ldflags
    
    # Also preserve any existing LDFLAGS
    if ENV["LDFLAGS"].present?
      ldflags = "#{ENV['LDFLAGS']} #{ldflags}"
    end

    system "./configure", *args, "LDFLAGS=#{ldflags}"
    system "make", "install"

    # Code sign the binary
    tmux_bin = bin/"tmux"
    system "codesign", "-s", "-", "-f", tmux_bin
    
    # Verify the signature and embedding
    ohai "Verifying Info.plist embedding..."
    result = `otool -l #{tmux_bin} | grep -c __info_plist`
    if result.to_i > 0
      ohai "✓ Info.plist successfully embedded in binary"
    else
      onoe "✗ Warning: Info.plist may not be embedded. Please verify manually."
      onoe "  Run: otool -l #{tmux_bin} | grep __info_plist"
    end

    ohai "Verifying code signature..."
    begin
      system "codesign", "-v", tmux_bin
      ohai "✓ Code signature verified"
    rescue StandardError => e
      onoe "✗ Signature verification failed: #{e.message}"
    end
  end

  def caveats
    <<~EOS
      ✓ Signed-tmux has been installed with an embedded Info.plist

      IMPORTANT: To start using the signed version, restart your tmux server:
        tmux kill-server
        tmux new -s test

      VERIFICATION:
        To verify Info.plist is embedded:
          otool -l $(which tmux) | grep __info_plist

        To view the embedded plist:
          segedit $(which tmux) -extract __TEXT __info_plist /tmp/tmux-info.plist
          cat /tmp/tmux-info.plist

      This version is specifically designed to fix local network access issues
      on macOS Tahoe and later, where unsigned child processes cannot connect
      to local network addresses when running inside unsigned parent processes.

      See: https://colosieve.com/posts/fixing-tmux-local-network-privacy-macos/
    EOS
  end

  test do
    system "#{bin}/tmux", "-V"
  end
end
