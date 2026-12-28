#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Mutation test driver.

Copies solution/ and verifier/ into a temporary tree, checks the pristine
reference passes the verifier, then applies eight behavioural mutations to
the copied solution and expects the verifier to fail each time.
"""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile


MUTANTS = [
    {
        'name': 'm1_stale_search_overwrites_new_search',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': "      if (gen != _generation) return;\n      if (page.notModified) {",
        'new': "      // MUTANT m1: stale response guard removed\n      if (page.notModified) {",
        'why': 'old search/filter response may overwrite the newer one',
    },
    {
        'name': 'm2_page_dedupe_disabled',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': "      if (seen.contains(p.waybill)) continue;\n      seen.add(p.waybill);",
        'new': "      // MUTANT m2: duplicate waybill check removed\n      seen.add(p.waybill);",
        'why': 'duplicate waybills across pages are shown twice',
    },
    {
        'name': 'm3_intake_key_not_reused',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': """    if (op == null) {
      op = PendingOp(
        kind: 'intake',
        waybill: waybill,
        slot: slot,
        idempotencyKey: _newKey(),
      );
    } else {
      op.slot = slot;
    }
    await store.write(key, jsonEncode(op.toJson()));""",
        'new': """    // MUTANT m3: always generate a fresh key on every attempt
    op = PendingOp(
      kind: 'intake',
      waybill: waybill,
      slot: slot,
      idempotencyKey: _newKey(),
    );
    await store.write(key, jsonEncode(op.toJson()));""",
        'why': 'intake retries do not reuse the persisted key',
    },
    {
        'name': 'm4_pickup_retry_new_key',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': """          await _delay(Duration(seconds: wait));
          await _sendPickup(op, attempts: attempts + 1);""",
        'new': """          await _delay(Duration(seconds: wait));
          // MUTANT m4: new key on retry
          op.idempotencyKey = _newKey();
          await store.write(_pickupKey(op.parcelId!), jsonEncode(op.toJson()));
          await _sendPickup(op, attempts: attempts + 1);""",
        'why': '429 retry uses a new idempotency key',
    },
    {
        'name': 'm5_412_drops_draft',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': """        '版本冲突：已更新版本到 v' + (v == null ? '?' : v.toString()) + '，已保留草稿，请重试',
      );
      return;""",
        'new': """        '版本冲突：已更新版本到 v' + (v == null ? '?' : v.toString()) + '，已保留草稿，请重试',
      );
      // MUTANT m5: drop the draft on 412
      await store.remove('draft:scan');
      scanValue = null;
      selectedSlot = null;
      return;""",
        'why': '412 clears scan value and chosen slot',
    },
    {
        'name': 'm6_refresh_not_single_flight',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': """    final Future<void>? inflight = _refreshing;
    if (inflight != null) {
      await inflight;
      return;
    }""",
        'new': """    // MUTANT m6: no single-flight sharing
    final Future<void>? inflight = _refreshing;
    if (false && inflight != null) {
      await inflight;
      return;
    }""",
        'why': 'concurrent callers each trigger their own token refresh',
    },
    {
        'name': 'm7_returned_resurrected',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': """  static bool _visible(Parcel p) {
    return p.state != 'returned' && p.state != 'transferred';
  }""",
        'new': """  static bool _visible(Parcel p) {
    // MUTANT m7: returned/transferred are no longer hidden
    return true;
  }""",
        'why': 'returned/transferred parcels show up in active lists',
    },
    {
        'name': 'm8_already_picked_shown_as_success',
        'file': 'solution/lib/data/parcel_controller.dart',
        'old': "        _setNotice('pickup_already_picked', '已被取件：' + op.waybill + '，未核销成功');",
        'new': "        _setNotice('pickup_already_picked', '取件成功：' + op.waybill + '，已核销'); // MUTANT m8",
        'why': '409 already picked is displayed as a successful pickup',
    },
]


def find_flutter():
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


def run(cmd, cwd, timeout=900, env=None):
    try:
        proc = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              text=True, timeout=timeout, env=env, encoding='utf-8', errors='replace')
        return proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as exc:
        out = exc.stdout or ''
        if isinstance(out, bytes):
            out = out.decode('utf-8', errors='replace')
        return 124, out + '\nTIMEOUT after ' + str(timeout) + 's'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--log', default=None)
    parser.add_argument('--flutter', default=None)
    args = parser.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    flutter = args.flutter or find_flutter()
    if not flutter:
        print('NO_FLUTTER: set FLUTTER or put flutter on PATH')
        return 2
    tmp = tempfile.mkdtemp(prefix='nanhe-mutants-')
    flenv = dict(os.environ)
    flenv.update({'CI': 'true', 'BOT': 'true', 'FLUTTER_SUPPRESS_ANALYTICS': 'true'})
    lines = []
    try:
        shutil.copytree(os.path.join(root, 'solution'), os.path.join(tmp, 'solution'),
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        shutil.copytree(os.path.join(root, 'verifier'), os.path.join(tmp, 'verifier'),
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        rc, out = run([flutter, '--no-version-check', 'pub', 'get'], os.path.join(tmp, 'verifier'), timeout=300, env=flenv)
        lines.append('PUB_GET exit=' + str(rc)); print(lines[-1], flush=True)
        if rc != 0:
            lines.append(out[-2000:])
            print('\n'.join(lines))
            return 1
        rc, out = run([flutter, '--no-version-check', 'test'], os.path.join(tmp, 'verifier'), timeout=180, env=flenv)
        lines.append('BASELINE exit=' + str(rc)); print(lines[-1], flush=True)
        if rc != 0:
            lines.append(out[-4000:])
            print('\n'.join(lines))
            return 1
        killed = 0
        for mut in MUTANTS:
            target = os.path.join(tmp, mut['file'])
            with open(target, 'r', encoding='utf-8') as fh:
                original = fh.read()
            count = original.count(mut['old'])
            if count < 1:
                lines.append('MUTANT ' + mut['name'] + ': PATCH_NOT_FOUND')
                print('\n'.join(lines))
                return 1
            mutated = original.replace(mut['old'], mut['new'], 1)
            with open(target, 'w', encoding='utf-8', newline='\n') as fh:
                fh.write(mutated)
            try:
                rc, out = run([flutter, '--no-version-check', 'test'], os.path.join(tmp, 'verifier'), timeout=180, env=flenv)
            finally:
                with open(target, 'w', encoding='utf-8', newline='\n') as fh:
                    fh.write(original)
            if rc != 0:
                killed += 1
                lines.append('MUTANT ' + mut['name'] + ': KILLED (' + mut['why'] + ') exit=' + str(rc)); print(lines[-1], flush=True)
            else:
                lines.append('MUTANT ' + mut['name'] + ': SURVIVED (' + mut['why'] + ')')
                print(lines[-1], flush=True)
        lines.append('MUTANTS_KILLED ' + str(killed) + '/' + str(len(MUTANTS)))
        text = '\n'.join(lines) + '\n'
        print(text, end='')
        if args.log:
            os.makedirs(os.path.dirname(args.log), exist_ok=True)
            with open(args.log, 'w', encoding='utf-8', newline='\n') as fh:
                fh.write(text)
        return 0 if killed == len(MUTANTS) else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    sys.exit(main())