#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Run the whole verifier: Flutter widget tests + HTTP replay + independent oracle.

Writes a deterministic report (exit codes and pass counts, no timestamps).
"""
import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.request


def free_port():
    s = socket.socket()
    s.bind(('127.0.0.1', 0))
    port = s.getsockname()[1]
    s.close()
    return port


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


def run_capture(cmd, cwd, log_path, timeout=900, env=None):
    proc = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, timeout=timeout, env=env, encoding='utf-8', errors='replace')
    text = proc.stdout or ''
    os.makedirs(os.path.dirname(log_path), exist_ok=True)
    with open(log_path, 'w', encoding='utf-8', newline='\n') as fh:
        fh.write(text)
    return proc.returncode, text


def wait_health(base, timeout=25.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(base + '/health', timeout=2) as resp:
                if resp.status == 200:
                    return True
        except Exception:
            time.sleep(0.15)
    return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--flutter', default=None)
    parser.add_argument('--seeds', default='13221,99007')
    parser.add_argument('--report', default=None)
    parser.add_argument('--skip-flutter', action='store_true')
    args = parser.parse_args()

    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(here)
    outdir = os.path.join(root, 'verification')
    os.makedirs(outdir, exist_ok=True)
    report_path = args.report or os.path.join(outdir, 'report.json')
    phases = []
    node = os.environ.get('NODE') or shutil.which('node') or 'node'
    py = sys.executable

    def add_phase(name, rc, detail=None):
        phases.append({'name': name, 'ok': rc == 0, 'exit': rc, 'detail': detail or ''})
        print(('PASS ' if rc == 0 else 'FAIL ') + name)

    # Deterministic seeds
    seed_main = os.path.join(root, 'mock-express', 'data', 'seed.json')
    rc, _ = run_capture([py, os.path.join(root, 'tools', 'gen_seed.py'), '--seed', '13221',
                         '--out', seed_main], root, os.path.join(outdir, 'gen-seed-13221.log'), timeout=120)
    add_phase('gen_seed_13221', rc)

    # Replay + oracle for each seed
    seed_summaries = []
    for seed in [s.strip() for s in args.seeds.split(',') if s.strip()]:
        seed_file = seed_main if seed == '13221' else os.path.join(outdir, 'seed-' + seed + '.json')
        if seed != '13221':
            rc, _ = run_capture([py, os.path.join(root, 'tools', 'gen_seed.py'), '--seed', seed,
                                 '--out', seed_file], root, os.path.join(outdir, 'gen-seed-' + seed + '.log'),
                                timeout=120)
            add_phase('gen_seed_' + seed, rc)
        port = free_port()
        base = 'http://127.0.0.1:' + str(port)
        log_file = os.path.join(outdir, 'mock-' + seed + '.jsonl')
        if os.path.exists(log_file):
            os.remove(log_file)
        env = dict(os.environ)
        env.update({'PORT': str(port), 'SEED_FILE': seed_file, 'LOG_FILE': log_file,
                    'PAGE_SIZE': '20', 'TOKEN_TTL': '120'})
        server_log = os.path.join(outdir, 'mock-' + seed + '.out')
        with open(server_log, 'w', encoding='utf-8') as out_fh:
            proc = subprocess.Popen([node, os.path.join(root, 'mock-express', 'server.mjs')], cwd=root,
                                    env=env, stdout=out_fh, stderr=subprocess.STDOUT)
        try:
            if not wait_health(base):
                add_phase('mock_start_' + seed, 1)
                continue
            add_phase('mock_start_' + seed, 0)
            replay_out = os.path.join(outdir, 'replay-' + seed + '.json')
            rc, text = run_capture([py, os.path.join(here, 'replay.py'), '--base-url', base,
                                    '--out', replay_out], root,
                                   os.path.join(outdir, 'replay-' + seed + '.log'), timeout=300)
            add_phase('replay_' + seed, rc, text.strip().splitlines()[-1] if text.strip() else '')
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        oracle_out = os.path.join(outdir, 'oracle-' + seed + '.json')
        rc, text = run_capture([py, os.path.join(here, 'oracle.py'), '--seed', seed_file,
                                '--log', log_file, '--trace', os.path.join(outdir, 'replay-' + seed + '.json'),
                                '--out', oracle_out], root,
                               os.path.join(outdir, 'oracle-' + seed + '.log'), timeout=120)
        add_phase('oracle_' + seed, rc, text.strip().splitlines()[-1] if text.strip() else '')
        if os.path.isfile(oracle_out):
            with open(oracle_out, 'r', encoding='utf-8') as fh:
                o = json.load(fh)
            seed_summaries.append({
                'seed': seed,
                'oracle_checks_total': o.get('checks_total'),
                'oracle_checks_passed': o.get('checks_passed'),
                'check_names': [c['name'] for c in o.get('checks', [])],
            })

    # Flutter tests (solution smoke + independent verifier)
    flutter_cli = find_flutter(args.flutter)
    if args.skip_flutter:
        add_phase('flutter_skipped_by_flag', 1, 'not executed')
    elif not flutter_cli:
        add_phase('flutter_missing', 1, 'set FLUTTER or install Flutter 3.24.5')
    else:
        env = dict(os.environ)
        env.setdefault('FLUTTER_SUPPRESS_ANALYTICS', 'true')
        env.setdefault('CI', 'true')
        rc, _ = run_capture([flutter_cli, '--no-version-check', '--version'], root, os.path.join(outdir, 'flutter-version.log'),
                            timeout=600, env=env)
        add_phase('flutter_version', rc)
        for name, sub in (('solution', 'solution'), ('verifier', 'verifier')):
            rc, _ = run_capture([flutter_cli, '--no-version-check', 'pub', 'get'], os.path.join(root, sub),
                                os.path.join(outdir, 'pub-get-' + name + '.log'), timeout=600, env=env)
            add_phase('pub_get_' + name, rc)
        rc, _ = run_capture([flutter_cli, '--no-version-check', 'test'], os.path.join(root, 'solution'),
                            os.path.join(outdir, 'flutter-solution.log'), timeout=900, env=env)
        add_phase('flutter_test_solution', rc)
        rc, _ = run_capture([flutter_cli, '--no-version-check', 'test'], os.path.join(root, 'verifier'),
                            os.path.join(outdir, 'flutter-verifier.log'), timeout=900, env=env)
        add_phase('flutter_test_verifier', rc)

    ok = all(p['ok'] for p in phases)
    report = {
        'verifier': 'nanhe-parcel-verifier',
        'version': '1.0',
        'ok': ok,
        'phases': phases,
        'seed_runs': seed_summaries,
    }
    os.makedirs(os.path.dirname(report_path), exist_ok=True)
    with open(report_path, 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    print(('VERIFIER_OK' if ok else 'VERIFIER_FAIL') + ' phases=' + str(len(phases)))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())