#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Two cold verification runs; compare deterministic digests and print REPRODUCIBLE.

A cold run removes Flutter build/analysis caches and all generated verification
artifacts, regenerates seeds and mock logs, and re-runs Flutter tests plus the
HTTP replay/oracle for both the public and a hidden seed.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time


def digest_of(report_path, outdir):
    with open(report_path, 'r', encoding='utf-8') as fh:
        report = json.load(fh)
    normalized = {
        'ok': report.get('ok'),
        'phases': [[p['name'], p['exit']] for p in report.get('phases', [])],
        'seed_runs': [
            {'seed': s['seed'], 'total': s['oracle_checks_total'], 'passed': s['oracle_checks_passed'],
             'checks': s['check_names']}
            for s in report.get('seed_runs', [])
        ],
    }
    text = json.dumps(normalized, ensure_ascii=False, sort_keys=True)
    return hashlib.sha256(text.encode('utf-8')).hexdigest(), normalized


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--flutter', default=None)
    args = parser.parse_args()
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    outdir = os.path.join(root, 'verification')
    report_path = os.path.join(outdir, 'report.json')
    digests = []
    for run in (1, 2):
        for rel in ('solution/.dart_tool', 'solution/build', 'verifier/.dart_tool', 'verifier/build',
                    'mock-express/logs'):
            target = os.path.join(root, rel)
            if os.path.isdir(target):
                shutil.rmtree(target, ignore_errors=True)
        for name in os.listdir(outdir) if os.path.isdir(outdir) else []:
            if (name.startswith('replay-') or name.startswith('oracle-') or name.startswith('mock-')
                    or name.startswith('cold-') or name.startswith('seed-')
                    or name in ('report.json', 'flutter-solution.log', 'flutter-verifier.log')
                    or name.startswith('gen-seed-') or name.startswith('pub-get-')):
                p = os.path.join(outdir, name)
                if os.path.isfile(p):
                    try:
                        os.remove(p)
                    except OSError:
                        pass  # A stale file held by another process does not block verification.
        cmd = [sys.executable, os.path.join(root, 'verifier', 'run.py'), '--report', report_path]
        if args.flutter:
            cmd += ['--flutter', args.flutter]
        log_path = os.path.join(outdir, 'cold-' + str(run) + '.log')
        with open(log_path, 'w', encoding='utf-8') as fh:
            proc = subprocess.run(cmd, cwd=root, stdout=fh, stderr=subprocess.STDOUT, text=True)
        if proc.returncode != 0:
            print('COLD_RUN_FAIL run=' + str(run) + ' exit=' + str(proc.returncode))
            return 1
        digest, normalized = digest_of(report_path, outdir)
        digests.append(digest)
        print('COLD_START_' + str(run) + '_DIGEST=' + digest)
    lines = [
        'COLD_START_1_DIGEST=' + digests[0],
        'COLD_START_2_DIGEST=' + digests[1],
    ]
    ok = digests[0] == digests[1]
    lines.append('REPRODUCIBLE' if ok else 'NOT_REPRODUCIBLE')
    lines.append('scope=flutter_unit_widget_tests + mock_replay_oracle(public_seed+hidden_seed); android_emulator=not_run')
    text = '\n'.join(lines) + '\n'
    print(text, end='')
    with open(os.path.join(outdir, 'cold-start.log'), 'w', encoding='utf-8', newline='\n') as fh:
        fh.write(text)
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())