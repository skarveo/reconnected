#!/usr/bin/env python3
"""Requires an installed, user-authorized worker; simulates a denied launching terminal.

The test shim only DENIES event access. It is injected into the controller, never
into the launchd worker. The real worker must pass macOS authorization itself.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

binary = str(Path(sys.argv[1] if len(sys.argv) > 1 else '/opt/homebrew/bin/reconnected').resolve())
with tempfile.TemporaryDirectory(prefix='reconnected permission test ') as directory:
    root = Path(directory)
    source = root / 'deny.c'
    library = root / 'deny.dylib'
    source.write_text('''#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
static bool deny(void) {
    fputs("TEST: foreground mouse access denied\\n", stderr);
    return false;
}
__attribute__((used)) static struct { const void *replacement; const void *original; }
interpose __attribute__((section("__DATA,__interpose"))) = {
    (const void *)deny, (const void *)CGPreflightPostEventAccess
};
''')
    subprocess.run(['/usr/bin/xcrun', 'clang', '-dynamiclib', str(source), '-framework', 'CoreGraphics', '-o', str(library)], check=True)
    env = dict(os.environ, RECONNECTED_HOME=str(root / 'state'))
    controller_env = dict(env, DYLD_INSERT_LIBRARIES=str(library))
    try:
        started = subprocess.run([binary, 'start', '10s', '--interval', '1s'], env=controller_env,
                                 capture_output=True, text=True, timeout=20)
        print(started.stdout + started.stderr, end='')
        assert started.returncode == 0, 'A denied terminal must be able to start the separately authorized worker'
        status = subprocess.run([binary, 'status', '--json'], env=env,
                                capture_output=True, text=True, timeout=20, check=True)
        state = json.loads(status.stdout)
        assert state['running'] and state['mouse'], state
        print('PASS: background mouse session starts independently of foreground event permission')
    finally:
        subprocess.run([binary, 'stop'], env=env, capture_output=True, timeout=20, check=True)
