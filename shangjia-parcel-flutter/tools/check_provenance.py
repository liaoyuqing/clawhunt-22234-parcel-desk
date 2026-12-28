#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Verify the provenance table hashes and required licensing statements."""
import argparse
import hashlib
import os
import re
import sys


REQUIRED_PHRASES = [
    'AI 模型训练与评测',
    '改写加工',
    '再分发',
    'seed 13221',
    '合成',
]


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as fh:
        for chunk in iter(lambda: fh.read(65536), b''):
            h.update(chunk)
    return h.hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--log', default=None)
    args = parser.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    prov_path = os.path.join(root, 'PROVENANCE.md')
    with open(prov_path, 'r', encoding='utf-8') as fh:
        text = fh.read()
    lines = []
    failures = []

    def ok(name, cond, detail=''):
        if not cond:
            failures.append(name + (' ' + detail if detail else ''))
        lines.append(('PASS ' if cond else 'FAIL ') + name + ((' ' + detail) if detail else ''))

    for phrase in REQUIRED_PHRASES:
        ok('statement:' + phrase, phrase in text)
    rows = 0
    for line in text.splitlines():
        m = re.match(r'^\|\s*([^|]+?)\s*\|\s*([^|]+?)\s*\|\s*([^|]+?)\s*\|\s*([^|]+?)\s*\|\s*([0-9a-f]{64})\s*\|\s*([^|]+?)\s*\|\s*$', line)
        if not m:
            continue
        rel = m.group(1).strip()
        expected = m.group(5).strip()
        rows += 1
        path = os.path.join(root, rel)
        if not os.path.isfile(path):
            ok('hash:' + rel, False, 'missing file')
            continue
        actual = sha256(path)
        ok('hash:' + rel, actual == expected, actual[:12] + ' vs ' + expected[:12])
    ok('provenance_rows', rows >= 30, 'rows=' + str(rows))
    result = ('PROVENANCE_OK' if not failures else 'PROVENANCE_FAIL') + ' rows=' + str(rows) + ' failed=' + str(len(failures))
    lines.append(result)
    out = '\n'.join(lines) + '\n'
    print(out, end='')
    if args.log:
        os.makedirs(os.path.dirname(args.log), exist_ok=True)
        with open(args.log, 'w', encoding='utf-8', newline='\n') as fh:
            fh.write(out)
    return 0 if not failures else 1


if __name__ == '__main__':
    sys.exit(main())
