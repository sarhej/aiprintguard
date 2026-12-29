# Homebrew formula (build from source).
# Usage in a personal tap:
#   brew tap sarhej/tap
#   brew install aiprintguard
class Aiprintguard < Formula
  desc "Local macOS guard against AI app device fingerprinting"
  homepage "https://github.com/sarhej/aiprintguard"
  url "https://github.com/sarhej/aiprintguard/archive/refs/tags/v1.0.0.tar.gz"
  sha256 "REPLACE_AFTER_FIRST_RELEASE"
  license "MIT"
  head "https://github.com/sarhej/aiprintguard.git", branch: "main"

  depends_on :macos
  depends_on xcode: ["15.0", :build]

  def install
    system "swift", "build", "-c", "release", "--product", "aiprintguard-cli"
    system "swift", "build", "-c", "release", "--product", "AIPrintGuard"
    bin.install ".build/release/aiprintguard-cli"
    prefix.install "Resources"
    (bin/"aiprintguard-app").write <<~EOS
      #!/bin/bash
      exec "#{Dir.pwd}/.build/release/AIPrintGuard" "$@"
    EOS
  end

  test do
    system "#{bin}/aiprintguard-cli", "scan"
  end
end