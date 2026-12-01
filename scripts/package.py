#!/usr/bin/env python3
"""Create a source tarball and a local or publishable Homebrew tap."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import tarfile
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent.parent
VERSION = '0.1.1'
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--url', help='HTTPS URL where you will upload the generated archive')
parser.add_argument('--homepage', help='Project homepage for a published tap')
args = parser.parse_args()
if args.url and (urlparse(args.url).scheme != 'https' or not urlparse(args.url).netloc):
    parser.error('--url must be an absolute HTTPS URL')
if args.url and not args.homepage:
    parser.error('--homepage is required with --url')
if args.homepage and (urlparse(args.homepage).scheme != 'https' or not urlparse(args.homepage).netloc):
    parser.error('--homepage must be an absolute HTTPS URL')

dist = ROOT / 'dist'
dist.mkdir(exist_ok=True)
archive = dist / f'reconnected-{VERSION}.tar.gz'
# Package only the explicitly listed source and documentation, never local state or caches.
with tarfile.open(archive, 'w:gz') as tar:
    for name in ['Package.swift', 'Sources', 'Tests', 'scripts', 'README.md', 'LICENSE']:
        tar.add(ROOT / name, arcname=f'reconnected-{VERSION}/{name}',
                filter=lambda item: None if '__pycache__' in item.name else item)
sha = hashlib.sha256(archive.read_bytes()).hexdigest()
tap = dist / 'homebrew-reconnected'
(tap / 'Formula').mkdir(parents=True, exist_ok=True)

def ruby(text):
    return "'" + text.replace('\\', '\\\\').replace("'", "\\'") + "'"

url = args.url or archive.as_uri()
homepage = args.homepage or ROOT.as_uri()
formula = f'''class Reconnected < Formula
  desc "Timed macOS keep-awake sessions with optional mouse movement"
  homepage {ruby(homepage)}
  url {ruby(url)}
  version "{VERSION}"
  sha256 "{sha}"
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
    assert_match "reconnected {VERSION}", shell_output("#{{bin}}/reconnected --version")
    assert_match "Usage:", shell_output("#{{bin}}/reconnected --help")
    assert_match "duration", shell_output("#{{bin}}/reconnected start nonsense 2>&1", 1)
  end
end
'''
(tap / 'Formula' / 'reconnected.rb').write_text(formula)
(tap / 'README.md').write_text('# reconnected Homebrew tap\n\n' +
    ('Local source archive. See the source project README for publishing instructions.\n' if not args.url else
     'Install with `brew install OWNER/reconnected/reconnected` after replacing OWNER with the tap owner.\n'))
if not (tap / '.git').exists():
    subprocess.run(['git', 'init', '-q', '-b', 'main', str(tap)], check=True)
subprocess.run(['git', '-C', str(tap), 'add', 'Formula/reconnected.rb', 'README.md'], check=True)
changed = subprocess.run(['git', '-C', str(tap), 'diff', '--cached', '--quiet']).returncode
if changed:
    subprocess.run(['git', '-C', str(tap), '-c', 'user.name=reconnected packaging',
                    '-c', 'user.email=packaging@localhost', '-c', 'commit.gpgsign=false',
                    'commit', '-qm', f'Package reconnected {VERSION}'], check=True)
print(f'Archive: {archive}\nSHA256: {sha}\nTap: {tap}')
if args.url:
    print('Upload this exact archive to the requested URL, then publish the generated tap repository.')
else:
    print(f'Install:\n  brew tap reconnected/local "{tap}"\n  brew install reconnected/local/reconnected')
