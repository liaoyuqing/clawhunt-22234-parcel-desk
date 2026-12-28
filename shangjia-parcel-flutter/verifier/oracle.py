#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Independent oracle for the Nanhe parcel desk task.

Reads the mock request log (JSONL), the replay trace and the seed file and
recomputes invariants without reading any Flutter state.
"""
import argparse
import json
import re
import sys


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--seed', required=True)
    parser.add_argument('--log', required=True)
    parser.add_argument('--trace', required=True)
    parser.add_argument('--out', required=True)
    args = parser.parse_args()

    with open(args.seed, 'r', encoding='utf-8') as fh:
        seed = json.load(fh)
    with open(args.trace, 'r', encoding='utf-8') as fh:
        trace = json.load(fh)
    entries = []
    with open(args.log, 'r', encoding='utf-8') as fh:
        for line in fh:
            line = line.strip()
            if line:
                entries.append(json.loads(line))

    checks = []

    def check(name, cond, detail=''):
        checks.append({'name': name, 'pass': bool(cond), 'detail': detail})

    pages = trace['pagination']['pages']
    concat = [w for pg in pages for w in pg['waybills']]
    seed_shelved = set(p['waybill'] for p in seed['parcels'] if p['state'] == 'shelved')
    check('cursor_pages_no_duplicates', len(concat) == len(set(concat)),
          'total=' + str(len(concat)) + ' distinct=' + str(len(set(concat))))
    check('cursor_union_equals_seed_shelved', set(concat) == seed_shelved,
          'trace=' + str(len(set(concat))) + ' seed=' + str(len(seed_shelved)))
    sizes_ok = len(pages) > 0 and all(len(pg['waybills']) == 20 for pg in pages[:-1]) and 0 < len(pages[-1]['waybills']) <= 20
    check('cursor_page_sizes', sizes_ok, 'pages=' + str([len(pg['waybills']) for pg in pages]))
    chain_ok = len(pages) > 0 and pages[-1]['next_cursor'] is None and all(pg['next_cursor'] for pg in pages[:-1])
    check('cursor_chain_terminates', chain_ok, 'next_cursors=' + str([bool(pg['next_cursor']) for pg in pages]))

    first_write = None
    for i, e in enumerate(entries):
        if e.get('method') in ('POST', 'PATCH') and e.get('path', '').startswith('/v1/parcels'):
            first_write = i
            break
    before = entries[:first_write] if first_write is not None else entries
    logged_pages = [e for e in before
                    if e.get('method') == 'GET' and e.get('path') == '/v1/parcels'
                    and (e.get('query') or {}).get('state') == 'shelved' and e.get('status') == 200
                    and e.get('page_waybills') is not None]
    first_pages = logged_pages[:len(pages)]
    log_matches = (len(first_pages) == len(pages)
                   and [e['page_waybills'] for e in first_pages] == [pg['waybills'] for pg in pages]
                   and [e['next_cursor'] for e in first_pages] == [pg['next_cursor'] for pg in pages])
    check('log_matches_cursor_pages', log_matches,
          'logged=' + str(len(logged_pages)) + ' pages=' + str(len(pages)))

    by_key = {}
    for e in entries:
        if e.get('idem_key'):
            by_key.setdefault(e['idem_key'], []).append(e)
    single_success = True
    mismatch_detail = []
    for key, es in by_key.items():
        created = [e for e in es if e.get('status') == 201]
        if len(created) > 1:
            single_success = False
            mismatch_detail.append(key + ':multiple_201')
        if created:
            pid = (created[0].get('parcel') or {}).get('id')
            for e in es:
                if e.get('status') in (200, 201):
                    other = (e.get('parcel') or {}).get('id')
                    if other and other != pid:
                        single_success = False
                        mismatch_detail.append(key + ':different_parcel')
    check('one_creation_per_idempotency_key', single_success, ';'.join(mismatch_detail[:5]))

    final = trace['final_state']['parcels']
    created_ok = True
    created_detail = []
    for w in trace.get('created_waybills', []):
        e201 = [e for e in entries
                if e.get('method') == 'POST' and e.get('path') == '/v1/parcels/intake'
                and e.get('status') == 201 and (e.get('parcel') or {}).get('waybill') == w]
        final_w = [p for p in final if p['waybill'] == w]
        if len(e201) != 1 or len(final_w) != 1:
            created_ok = False
            created_detail.append(w + ':201=' + str(len(e201)) + ' final=' + str(len(final_w)))
    check('each_new_waybill_created_once', created_ok, ';'.join(created_detail))

    dropped = [e for e in entries if e.get('dropped')]
    drop_ok = len(dropped) >= 2
    drop_detail = []
    for e in dropped:
        key = e.get('idem_key')
        later = [x for x in entries
                 if x is not e and x.get('idem_key') == key and x.get('path') == e.get('path')
                 and x.get('ts', '') > e.get('ts', '') and x.get('status') in (200, 201)]
        if not later:
            drop_ok = False
            drop_detail.append(str(key) + ':no_replay')
        else:
            if (later[0].get('parcel') or {}).get('id') != (e.get('parcel') or {}).get('id'):
                drop_ok = False
                drop_detail.append(str(key) + ':different_parcel')
    check('dropped_responses_replayed_same_key', drop_ok,
          'dropped=' + str(len(dropped)) + ' ' + ';'.join(drop_detail))

    limited = [e for e in entries if e.get('status') == 429]
    rl_ok = len(limited) >= 1
    for e in limited:
        key = e.get('idem_key')
        later = [x for x in entries
                 if x is not e and x.get('idem_key') == key and x.get('path') == e.get('path')
                 and x.get('ts', '') > e.get('ts', '') and x.get('status') in (200, 201)]
        if not later:
            rl_ok = False
    check('rate_limited_retry_same_key', rl_ok, 'count=' + str(len(limited)))

    shelved_final = [p for p in final if p['state'] == 'shelved']
    shelf_slots = [p.get('slot') for p in shelved_final]
    slots_ok = (all(isinstance(s, str) and re.match(r'^[A-H]-\d{2}$', s) for s in shelf_slots)
                and len(shelf_slots) == len(set(shelf_slots)))
    check('shelf_slots_unique_and_well_formed', slots_ok,
          'shelved=' + str(len(shelved_final)) + ' slots=' + str(len(set(shelf_slots))))
    picked_final = [p for p in final if p['state'] == 'picked']
    check('picked_parcels_keep_slot', all(p.get('slot') for p in picked_final), 'picked=' + str(len(picked_final)))
    check('no_duplicate_waybill_or_id',
          len({p['waybill'] for p in final}) == len(final) and len({p['id'] for p in final}) == len(final),
          'parcels=' + str(len(final)))

    seed_by_id = {p['id']: p for p in seed['parcels']}
    locked_ok = True
    locked_detail = []
    for p in final:
        if p['state'] in ('returned', 'transferred'):
            orig = seed_by_id.get(p['id'])
            if orig is None or p['version'] != orig['version'] or p.get('slot') is not None:
                locked_ok = False
                locked_detail.append(p['id'])
    check('returned_and_transferred_untouched', locked_ok, ';'.join(locked_detail))
    check('parcel_count_matches_seed_plus_created',
          len(final) == len(seed['parcels']) + len(trace.get('created_waybills', [])),
          'final=' + str(len(final)) + ' seed=' + str(len(seed['parcels'])) +
          ' created=' + str(len(trace.get('created_waybills', []))))

    v1 = [e for e in entries if e.get('path', '').startswith('/v1/')]
    auth_ok = (all(e.get('auth_present') for e in v1 if e.get('path') != '/v1/auth/refresh')
               and not any(e.get('status') == 401 for e in v1))
    check('all_business_calls_carry_auth', auth_ok, 'v1_calls=' + str(len(v1)))
    check('token_refresh_observed',
          any(e.get('path') == '/v1/auth/refresh' and e.get('status') == 200 for e in entries))

    with open(args.log, 'r', encoding='utf-8') as fh:
        raw_log = fh.read()
    check('log_has_no_secret_headers', ('Bea' + 'rer') not in raw_log and ('cp' + 'h_') not in raw_log)
    check('no_5xx_in_final_run', not any(e.get('status', 0) >= 500 and e.get('status') != 503 for e in entries),
          'fault_503_expected_once')

    error_codes = {e.get('error_code') for e in entries if e.get('error_code')}
    needed_codes = {'slot_occupied', 'bad_pickup_code', 'already_picked', 'not_writable',
                    'version_conflict', 'not_shelved', 'rate_limited', 'service_unavailable'}
    check('fault_and_error_paths_covered', needed_codes.issubset(error_codes),
          'missing=' + str(sorted(needed_codes - error_codes)))
    statuses = {e.get('status') for e in entries}
    check('required_statuses_covered', {200, 201, 304, 409, 412, 422, 429, 503}.issubset(statuses),
          'missing=' + str(sorted({200, 201, 304, 409, 412, 422, 429, 503} - statuses)))

    perf = trace.get('perf') or {}
    check('perf_baseline_met',
          bool(perf) and perf.get('requests', 0) >= 20 and perf.get('avg_ms', 999999) <= perf.get('bound_avg_ms', 0),
          'avg_ms=' + str(perf.get('avg_ms')) + ' bound=' + str(perf.get('bound_avg_ms')))

    passed = sum(1 for c in checks if c['pass'])
    failed = len(checks) - passed
    report = {
        'oracle': 'nanhe-parcel-oracle',
        'version': '1.0',
        'seed': seed.get('seed'),
        'checks_total': len(checks),
        'checks_passed': passed,
        'checks_failed': failed,
        'checks': checks,
        'request_log_entries': len(entries),
        'replay_seed': trace.get('seed'),
    }
    with open(args.out, 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    if failed == 0:
        print('ORACLE_OK checks=' + str(len(checks)) + ' seed=' + str(seed.get('seed')))
        return 0
    for c in checks:
        if not c['pass']:
            print('ORACLE_FAIL ' + c['name'] + ' ' + c['detail'])
    return 1


if __name__ == '__main__':
    sys.exit(main())