#!/usr/bin/env python3
"""Real launchd lifecycle checks, isolated from the user's normal session."""
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

binary = str(Path(sys.argv[1] if len(sys.argv) > 1 else '.build/release/reconnected').resolve())

def run(args, env, ok=True):
    result = subprocess.run([binary, *args], env=env, text=True, capture_output=True, timeout=20)
    if ok:
        assert result.returncode == 0, (args, result.stdout, result.stderr)
    return result

with tempfile.TemporaryDirectory(prefix='reconnected integration ') as root:
    env = dict(os.environ, RECONNECTED_HOME=root)
    def status():
        return json.loads(run(['status', '--json'], env).stdout)
    try:
        assert status()['running'] is False
        run(['start', '20s', '--no-mouse'], env)
        before = status()
        assert before['running'] and before['remainingSeconds'] > 0
        assert before['mouse'] is False
        pid = before['pid']
        assertions = subprocess.check_output(['/usr/bin/pmset', '-g', 'assertions'], text=True, errors='replace')
        assert f'pid {pid}(' in assertions and 'reconnected' in assertions
        assert 'PreventUserIdleSystemSleep' in assertions and 'PreventUserIdleDisplaySleep' in assertions
        assert run(['start', '10s', '--no-mouse'], env, ok=False).returncode != 0
        assert run(['restart', 'bad'], env, ok=False).returncode != 0
        assert run(['restart', '0.000000001s', '--no-mouse'], env, ok=False).returncode != 0
        assert status()['pid'] == pid
        run(['restart', '20s', '--no-mouse'], env)
        assert status()['pid'] != pid and status()['running']
        run(['stop'], env)
        assert status()['running'] is False
        run(['stop'], env)
        run(['start', '2s', '--no-mouse'], env)
        time.sleep(2.5)
        assert status()['running'] is False
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            futures = [pool.submit(run, ['start', '20s', '--no-mouse'], env, False) for _ in range(2)]
            codes = [future.result().returncode for future in futures]
        assert sum(code == 0 for code in codes) == 1, codes
        assert status()['running']
        print('PASS: background start, power assertions, duplicate/invalid preservation, restart, stop, expiry, concurrent starts')
    finally:
        run(['stop'], env, ok=False)
