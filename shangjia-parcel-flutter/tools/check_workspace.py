#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Run the independent verifier against the initial workspace; it MUST fail."""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile


def find_flutter(explicit=None):
    if explicit and os.path.isfile(explicit):
        return explicit
    env = os.environ.get('FLUTTER')
    if env and os.path.isfile(env):
        return env
    for name in ('flutter', 'flutter.bat'):
        found = shutil.which(name)
        if found:
            return found
    for cand in (r'D:\flutter\bin\flutter.bat', r'C:\flutter\bin\flutter.bat'):
        if os.path.isfile(cand):
            return cand
    return None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--flutter', default=None)
    parser.add_argument('--log', default=None)
    args = parser.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    flutter = args.flutter or find_flutter()
    if not flutter:
        print('NO_FLUTTER')
        return 2
    tmp = tempfile.mkdtemp(prefix='nanhe-ws-')
    env = dict(os.environ)
    env.update({'CI': 'true', 'BOT': 'true', 'FLUTTER_SUPPRESS_ANALYTICS': 'true'})
    lines = []
    try:
        shutil.copytree(os.path.join(root, 'workspace'), os.path.join(tmp, 'solution'),
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        shutil.copytree(os.path.join(root, 'verifier'), os.path.join(tmp, 'verifier'),
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        proc = subprocess.run([flutter, '--no-version-check', 'pub', 'get'], cwd=os.path.join(tmp, 'verifier'),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300, env=env,
                              encoding='utf-8', errors='replace')
        lines.append('WORKSPACE_PUB_GET exit=' + str(proc.returncode))
        proc = subprocess.run([flutter, '--no-version-check', 'test'], cwd=os.path.join(tmp, 'verifier'),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300, env=env,
                              encoding='utf-8', errors='replace')
        out = proc.stdout or ''
        tests_failed = proc.returncode != 0
        tail = '\n'.join(out.splitlines()[-3:])
        lines.append('WORKSPACE_VERIFIER_TEST exit=' + str(proc.returncode))
        lines.append(tail)
        lines.append('WORKSPACE_FAILS_AS_EXPECTED' if tests_failed else 'WORKSPACE_UNEXPECTEDLY_PASSED')
        text = '\n'.join(lines) + '\n'
        print(text, end='')
        if args.log:
            os.makedirs(os.path.dirname(args.log), exist_ok=True)
            with open(args.log, 'w', encoding='utf-8', newline='\n') as fh:
                fh.write(text + '\n--- last 80 lines of verifier output ---\n' +
                         '\n'.join(out.splitlines()[-80:]) + '\n')
        return 0 if tests_failed else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    sys.exit(main())
