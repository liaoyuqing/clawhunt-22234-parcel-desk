#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Structural and hygiene checks for the Nanhe parcel desk task package."""
import argparse
import json
import os
import re
import sys


REQUIRED = [
    'README.md', 'Dockerfile', 'PROVENANCE.md', 'MANIFEST.md',
    'brief/task.md', 'brief/feedback-r1.md', 'brief/feedback-r2.md', 'brief/feedback-r3.md',
    'openapi.yaml',
    'workspace/pubspec.yaml', 'workspace/lib/parcel_desk.dart', 'workspace/test/demo_smoke_test.dart',
    'solution/pubspec.yaml', 'solution/lib/parcel_desk.dart',
    'solution/lib/data/api_client.dart', 'solution/lib/data/parcel_controller.dart',
    'solution/lib/ui/parcel_app.dart',
    'verifier/pubspec.yaml', 'verifier/run.py', 'verifier/replay.py', 'verifier/oracle.py',
    'verifier/REVIEW.md',
    'mock-express/server.mjs', 'mock-express/data/seed.json',
    'tools/gen_seed.py', 'tools/check_package.py', 'tools/check_mutants.py', 'tools/check_provenance.py',
    'scripts/verify.sh', 'scripts/verify.py',
]

SEED_COUNTS = {'arrived': 40, 'shelved': 36, 'picked': 12, 'returned': 5, 'transferred': 3}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--log', default=None)
    args = parser.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    lines = []
    failures = []

    def ok(name, cond, detail=''):
        if not cond:
            failures.append(name + (' ' + detail if detail else ''))
        lines.append(('PASS ' if cond else 'FAIL ') + name + ((' ' + detail) if detail else ''))

    for rel in REQUIRED:
        path = os.path.join(root, rel)
        ok('exists:' + rel, os.path.isfile(path) and os.path.getsize(path) > 0)

    with open(os.path.join(root, 'mock-express', 'data', 'seed.json'), 'r', encoding='utf-8') as fh:
        seed = json.load(fh)
    ok('seed:13221', seed.get('seed') == 13221)
    ok('seed:4_stations', len(seed.get('stations', [])) == 4)
    ok('seed:3_staff', len(seed.get('staff', [])) == 3)
    ok('seed:96_parcels', len(seed.get('parcels', [])) == 96)
    counts = {}
    for p in seed.get('parcels', []):
        counts[p['state']] = counts.get(p['state'], 0) + 1
    ok('seed:state_counts', counts == SEED_COUNTS, str(counts))
    waybills = [p['waybill'] for p in seed['parcels']]
    ok('seed:unique_waybills', len(waybills) == len(set(waybills)))
    ok('seed:fictional_waybill_prefix', all(w.startswith('NH13221') for w in waybills))
    held = [p for p in seed['parcels'] if p['state'] in ('shelved', 'picked')]
    slots = [p['slot'] for p in held]
    ok('seed:held_have_slots', all(slots))
    ok('seed:slots_globally_unique', len(slots) == len(set(slots)))
    ok('seed:slot_format', all(re.match(r'^[A-H]-\d{2}$', s or '') for s in slots))
    ok('seed:picked_and_shelved_counts', len([p for p in held if p['state'] == 'picked']) == 12 and
       len([p for p in held if p['state'] == 'shelved']) == 36)

    test_dir = os.path.join(root, 'verifier', 'test')
    test_files = [f for f in os.listdir(test_dir) if f.endswith('_test.dart')]
    widgets = 0
    for f in test_files:
        with open(os.path.join(test_dir, f), 'r', encoding='utf-8') as fh:
            widgets += fh.read().count('testWidgets(')
    ok('verifier:tests_exist', len(test_files) >= 4, 'files=' + str(len(test_files)))
    ok('verifier:testwidget_count', widgets >= 10, 'count=' + str(widgets))
    ok('solution:has_sqlite_store', os.path.isfile(os.path.join(root, 'solution', 'lib', 'data', 'sqlite_local_store.dart')))

    hygiene_files = []
    for base, dirs, names in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.dart_tool', 'build', 'logs', '.git', 'data')]
        for n in names:
            if n.endswith(('.dart', '.py', '.mjs', '.js', '.md', '.yaml', '.yml', '.sh', '.json', '.txt')):
                hygiene_files.append(os.path.join(base, n))
    bad = []
    for path in hygiene_files:
        with open(path, 'r', encoding='utf-8', errors='replace') as fh:
            text = fh.read()
        for pat in ('cp' + 'h_', 'gh' + 'p_', 'gh' + 'o_', 'Authorization' + ': Bearer'):
            if pat in text:
                bad.append(os.path.relpath(path, root) + ':' + pat[:3])
    ok('hygiene:no_platform_key_or_literal_bearer_header', not bad, ';'.join(bad[:5]))

    result = ('PACKAGE_OK' if not failures else 'PACKAGE_FAIL') + ' checks=' + str(len(lines)) + ' failed=' + str(len(failures))
    lines.append(result)
    text = '\n'.join(lines) + '\n'
    print(text, end='')
    if args.log:
        os.makedirs(os.path.dirname(args.log), exist_ok=True)
        with open(args.log, 'w', encoding='utf-8', newline='\n') as fh:
            fh.write(text)
    return 0 if not failures else 1


if __name__ == '__main__':
    sys.exit(main())