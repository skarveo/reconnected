class Reconnected < Formula
  desc "Timed macOS keep-awake sessions with optional mouse movement"
  homepage "https://github.com/skarveo/reconnected"
  url "https://github.com/skarveo/reconnected/archive/cd6400d0fbad2992130289637166dccc7a7b1ef9.tar.gz"
  version "0.1.1"
  sha256 "0f2fcd0f1988850765a0e79d69b5c1396c74ec33eb544c51413081f43a551028"
  license "MIT"

  depends_on :macos
  on_macos do
    depends_on macos: :ventura
  end
  uses_from_macos "swift" => :build

  def install
    system "swift", "build", "--configuration", "release", "--disable-sandbox"
    output = Utils.safe_popen_read("swift", "build", "--configuration", "release", "--show-bin-path").strip
    bin.install File.join(output, "reconnected")
  end

  def caveats
    <<~EOS
      Start a session: reconnected start 6h
      Request mouse permission: reconnected configure
      Keep-awake only: reconnected start 6h --no-mouse
      Stop the session before upgrading or uninstalling: reconnected stop
    EOS
  end

  test do
    assert_match "reconnected 0.1.1", shell_output("#{bin}/reconnected --version")
    assert_match "Usage:", shell_output("#{bin}/reconnected --help")
    assert_match "duration", shell_output("#{bin}/reconnected start nonsense 2>&1", 1)
  end
end
