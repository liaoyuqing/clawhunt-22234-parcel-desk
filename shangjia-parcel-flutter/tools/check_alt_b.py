#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Run the independent verifier against the alternate correct implementation alt_b."""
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
    alt = os.path.join(root, 'verification', 'alt_b')
    flutter = args.flutter or find_flutter()
    if not flutter:
        print('NO_FLUTTER')
        return 2
    if not os.path.isdir(alt):
        print('ALT_B_MISSING')
        return 1
    tmp = tempfile.mkdtemp(prefix='nanhe-altb-')
    lines = []
    env = dict(os.environ)
    env.update({'CI': 'true', 'BOT': 'true', 'FLUTTER_SUPPRESS_ANALYTICS': 'true'})
    try:
        shutil.copytree(alt, os.path.join(tmp, 'solution'), ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        shutil.copytree(os.path.join(root, 'verifier'), os.path.join(tmp, 'verifier'),
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        proc = subprocess.run([flutter, '--no-version-check', 'pub', 'get'], cwd=os.path.join(tmp, 'verifier'),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300, env=env,
                              encoding='utf-8', errors='replace')
        lines.append('ALT_B_PUB_GET exit=' + str(proc.returncode))
        if proc.returncode != 0:
            lines.append(proc.stdout[-3000:])
            print('\n'.join(lines))
            return 1
        proc = subprocess.run([flutter, '--no-version-check', 'test'], cwd=os.path.join(tmp, 'verifier'),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300, env=env,
                              encoding='utf-8', errors='replace')
        lines.append('ALT_B_TEST exit=' + str(proc.returncode))
        tail = '\n'.join((proc.stdout or '').splitlines()[-40:])
        lines.append(tail)
        ok = proc.returncode == 0
        lines.append('ALT_B_OK' if ok else 'ALT_B_FAIL')
        text = '\n'.join(lines) + '\n'
        print(text, end='')
        if args.log:
            os.makedirs(os.path.dirname(args.log), exist_ok=True)
            with open(args.log, 'w', encoding='utf-8', newline='\n') as fh:
                fh.write(text)
        return 0 if ok else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    sys.exit(main())