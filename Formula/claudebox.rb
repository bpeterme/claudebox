class Claudebox < Formula
  desc "Claude Code container runtime — scoped per project, runs in Docker or Apple Container"
  homepage "https://github.com/bpeterme/claudebox"
  license "MIT"

  head "https://github.com/bpeterme/claudebox.git", branch: "dev"

  depends_on :macos

  def install
    version_str = build.head? ? "HEAD-#{`git rev-parse --short HEAD`.chomp}" : version.to_s
    inreplace "cbox.sh", '_CBOX_VERSION="dev"', "_CBOX_VERSION=\"#{version_str}\""
    bin.install "cbox.sh" => "cbox"
    (share/"claudebox").install "dockerfile", "cbox.env.example"
    # Newer files, only where the source has them (a tap formula may build an
    # older release, or HEAD before the tap was updated)
    %w[agents dockerfile.example].each { |f| (share/"claudebox").install f if File.exist?(f) }
    # Copied into each container at session start, for the agent to read
    (share/"claudebox").install "README.md", "CHANGELOG.md", "docs"
    zsh_completion.install "completions/_cbox"
    # The Mac's microphone for voice input (CBOX_AUDIO), built with Xcode's
    # command line tools, which Homebrew already needs
    if File.exist?("macos/cbox-mic.swift")
      system "swiftc", "-O", "-swift-version", "5", "-o", "cbox-mic", "macos/cbox-mic.swift"
      libexec.install "cbox-mic"
    end
  end

  def caveats
    <<~EOS
      claudebox requires Apple Container (macOS) or Docker to run containers.

      Build the container image before first use:
        cbox rebuild

      To configure claudebox, copy the example config:
        mkdir -p ~/.config/claudebox
        cp #{share}/claudebox/cbox.env.example ~/.config/claudebox/cbox.env
    EOS
  end

  test do
    assert_match "cbox HEAD-", shell_output("#{bin}/cbox version")
  end
end
