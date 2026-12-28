#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""API-level replay driver for the Nanhe parcel desk mock.

The driver only talks HTTP to the mock server and records what it observed.
It never imports the Flutter app and never reads app internals.
"""
import argparse
import json
import string
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


def hget(headers, name):
    for k, v in headers.items():
        if k.lower() == name.lower():
            return v
    return None


class Client:
    def __init__(self, base):
        self.base = base.rstrip('/')
        self.token = None

    def call(self, method, path, body=None, headers=None, timeout=15):
        hdrs = dict(headers or {})
        data = None
        if body is not None:
            data = json.dumps(body).encode('utf-8')
            hdrs.setdefault('Content-Type', 'application/json')
        req = urllib.request.Request(self.base + path, data=data, method=method, headers=hdrs)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read().decode('utf-8')
                payload = json.loads(raw) if raw else None
                return resp.status, dict(resp.headers), payload
        except urllib.error.HTTPError as err:
            raw = err.read().decode('utf-8')
            try:
                payload = json.loads(raw)
            except Exception:
                payload = {'raw': raw}
            return err.code, dict(err.headers), payload


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--base-url', required=True)
    parser.add_argument('--out', required=True)
    args = parser.parse_args()

    c = Client(args.base_url)
    trace = {'steps': [], 'created_waybills': [], 'pagination': {'state': 'shelved', 'pages': []}}

    st, h, health = c.call('GET', '/health')
    assert st == 200 and health.get('ok') is True, ('health', st, health)
    trace['seed'] = health.get('seed')
    trace['steps'].append({'step': 'health', 'status': st, 'parcels': health.get('parcels')})

    st, h, auth = c.call('POST', '/v1/auth/refresh', {'staff_id': 'S-01'})
    assert st == 200 and auth.get('access_token'), ('refresh', st, auth)
    c.token = auth['access_token']
    trace['steps'].append({'step': 'refresh', 'status': st, 'expires_in': auth.get('expires_in')})

    def auth_headers():
        return {'Authorization': 'Bearer ' + c.token}

    def page_all(state, q=None):
        pages = []
        items_all = []
        cursor = None
        for _ in range(80):
            qs = 'state=' + state
            if q:
                qs += '&q=' + urllib.parse.quote(q, safe='')
            if cursor:
                qs += '&cursor=' + urllib.parse.quote(cursor, safe='')
            st, h, j = c.call('GET', '/v1/parcels?' + qs, headers=auth_headers())
            assert st == 200, ('list failed', state, cursor, st, j)
            pages.append({
                'waybills': [p['waybill'] for p in j['items']],
                'next_cursor': j['next_cursor'],
                'items': j['items'],
            })
            items_all.extend(j['items'])
            cursor = j['next_cursor']
            if not cursor:
                break
        return pages, items_all

    shelved_pages, shelved = page_all('shelved')
    arrived_pages, arrived = page_all('arrived')
    picked_pages, picked = page_all('picked')
    returned_pages, returned = page_all('returned')
    transferred_pages, transferred = page_all('transferred')
    trace['pagination'] = {
        'state': 'shelved',
        'pages': [{'waybills': p['waybills'], 'next_cursor': p['next_cursor']} for p in shelved_pages],
    }
    trace['steps'].append({
        'step': 'walk_states', 'shelved': len(shelved), 'arrived': len(arrived),
        'picked': len(picked), 'returned': len(returned), 'transferred': len(transferred),
        'shelved_pages': len(shelved_pages),
    })

    # ETag / 304
    st, h, j = c.call('GET', '/v1/parcels?state=shelved', headers=auth_headers())
    assert st == 200
    etag = hget(h, 'etag')
    assert etag, 'missing etag'
    st304, h304, _ = c.call('GET', '/v1/parcels?state=shelved',
                            headers={'Authorization': 'Bearer ' + c.token, 'If-None-Match': etag})
    assert st304 == 304, ('etag 304', st304)
    trace['steps'].append({'step': 'etag_304', 'etag': etag, 'status': st304})

    # Search by waybill
    w_check = shelved[0]['waybill']
    st, h, j = c.call('GET', '/v1/parcels?state=shelved&q=' + urllib.parse.quote(w_check, safe=''),
                      headers=auth_headers())
    assert st == 200 and any(p['waybill'] == w_check for p in j['items'])
    trace['steps'].append({'step': 'search_waybill', 'q': w_check, 'status': st, 'count': len(j['items'])})

    # Detail
    st, h, j = c.call('GET', '/v1/parcels/' + urllib.parse.quote(arrived[0]['id'], safe=''),
                      headers=auth_headers())
    assert st == 200 and j['id'] == arrived[0]['id']
    trace['steps'].append({'step': 'detail', 'id': j['id'], 'status': st})

    # Reorder fault: page order can change, cursor offsets stay stable.
    c.call('POST', '/__control', {'reorder': True})
    st, h, j = c.call('GET', '/v1/parcels?state=shelved', headers=auth_headers())
    assert st == 200 and len(j['items']) > 0
    c.call('POST', '/__control', {'reorder': False})
    trace['steps'].append({'step': 'reorder', 'status': st, 'first': j['items'][0]['waybill']})

    # 503 fault then success
    c.call('POST', '/__control', {'fail503': {'endpoint': 'list', 'count': 1}})
    st503 = c.call('GET', '/v1/parcels?state=arrived', headers=auth_headers())[0]
    assert st503 == 503, ('expected 503', st503)
    st_ok = c.call('GET', '/v1/parcels?state=arrived', headers=auth_headers())[0]
    assert st_ok == 200
    trace['steps'].append({'step': 'fail503_list', 'first': st503, 'second': st_ok})

    # Slots and free slots (global unique shelf codes: A-H + -01..-08)
    all_slots = [p + '-' + str(n).zfill(2) for p in 'ABCDEFGH' for n in range(1,9)]
    used = set()
    for p in shelved + picked:
        if p.get('slot'):
            used.add(p['slot'])
    free = [s for s in all_slots if s not in used]
    occupied = [p['slot'] for p in shelved if p.get('slot')]
    assert len(free) >= 6, ('not enough free slots', len(free))
    assert occupied, 'no occupied shelf slots in seed'
    trace['steps'].append({'step': 'slots', 'free': len(free), 'occupied_sample': occupied[0]})

    stamp = str(int(time.time() * 1000))[-9:]

    # Intake new parcel with free slot, replay same key, rescan same waybill with new key.
    w1 = 'T' + stamp + '1'
    k1 = 'replay-intake-1-' + stamp
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': w1, 'slot': free[0]},
                      headers={**auth_headers(), 'Idempotency-Key': k1})
    assert st == 201 and j['parcel']['state'] == 'shelved' and j['parcel']['slot'] == free[0], (st, j)
    p1_id = j['parcel']['id']
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': w1, 'slot': free[0]},
                      headers={**auth_headers(), 'Idempotency-Key': k1})
    assert st == 200 and j['parcel']['id'] == p1_id, ('intake replay', st, j)
    k1b = 'replay-intake-1b-' + stamp
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': w1, 'slot': free[0]},
                      headers={**auth_headers(), 'Idempotency-Key': k1b})
    assert st == 200 and j['parcel']['id'] == p1_id, ('intake rescan', st, j)
    trace['created_waybills'].append(w1)
    trace['steps'].append({'step': 'intake_new_and_replay', 'waybill': w1, 'id': p1_id, 'statuses': [201, 200, 200]})

    # Intake into occupied slot -> 409, then reuse key with a free slot -> 201.
    w2 = 'T' + stamp + '2'
    k2 = 'replay-intake-2-' + stamp
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': w2, 'slot': occupied[0]},
                      headers={**auth_headers(), 'Idempotency-Key': k2})
    assert st == 409 and j['error']['code'] == 'slot_occupied', (st, j)
    assert j['error']['occupant']['waybill'] != w2
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': w2, 'slot': free[1]},
                      headers={**auth_headers(), 'Idempotency-Key': k2})
    assert st == 201 and j['parcel']['slot'] == free[1], ('slot retry', st, j)
    trace['created_waybills'].append(w2)
    trace['steps'].append({'step': 'intake_slot_occupied_then_free', 'waybill': w2, 'statuses': [409, 201]})

    # Intake with a dropped response, then same key replay.
    w3 = 'T' + stamp + '3'
    k3 = 'replay-intake-3-' + stamp
    c.call('POST', '/__control', {'drop': {'endpoint': 'intake', 'count': 1}})
    dropped = False
    try:
        c.call('POST', '/v1/parcels/intake', {'waybill': w3, 'slot': free[2]},
               headers={**auth_headers(), 'Idempotency-Key': k3})
    except Exception:
        dropped = True
    assert dropped, 'expected dropped intake response'
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': w3, 'slot': free[2]},
                      headers={**auth_headers(), 'Idempotency-Key': k3})
    assert st == 200 and j['parcel']['waybill'] == w3 and j['parcel']['slot'] == free[2], ('drop replay', st, j)
    trace['created_waybills'].append(w3)
    trace['steps'].append({'step': 'intake_drop_then_replay', 'waybill': w3, 'statuses': ['dropped', 200], 'id': j['parcel']['id']})

    # Existing returned waybill: intake returns original record, PATCH/pickup rejected.
    ret = returned[0]
    k4 = 'replay-intake-returned-' + stamp
    st, h, j = c.call('POST', '/v1/parcels/intake', {'waybill': ret['waybill']},
                      headers={**auth_headers(), 'Idempotency-Key': k4})
    assert st == 200 and j['parcel']['state'] == 'returned' and j['parcel']['id'] == ret['id'], (st, j)
    st, h, j = c.call('PATCH', '/v1/parcels/' + urllib.parse.quote(ret['id'], safe=''), {'slot': free[1]},
                      headers={**auth_headers(), 'If-Match': str(ret['version'])})
    assert st == 409 and j['error']['code'] == 'not_writable', (st, j)
    st, h, j = c.call('POST', '/v1/parcels/' + urllib.parse.quote(ret['id'], safe='') + '/pickup',
                      {'pickup_code': ret['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': 'replay-pick-returned-' + stamp})
    assert st == 409 and j['error']['code'] == 'not_writable', (st, j)
    trace['steps'].append({'step': 'returned_not_writable', 'waybill': ret['waybill'], 'statuses': [200, 409, 409]})

    # PATCH with If-Match: success, stale 412, then current version success.
    a1 = arrived[0]
    v1 = a1['version']
    st, h, j = c.call('PATCH', '/v1/parcels/' + a1['id'], {'slot': free[3]},
                      headers={**auth_headers(), 'If-Match': str(v1)})
    assert st == 200 and j['version'] == v1 + 1 and j['slot'] == free[3] and j['state'] == 'shelved', (st, j)
    st, h, j = c.call('PATCH', '/v1/parcels/' + a1['id'], {'slot': free[4]},
                      headers={**auth_headers(), 'If-Match': str(v1)})
    assert st == 412 and j['current_version'] == v1 + 1, ('stale patch', st, j)
    st, h, j = c.call('PATCH', '/v1/parcels/' + a1['id'], {'slot': free[4]},
                      headers={**auth_headers(), 'If-Match': str(v1 + 1)})
    assert st == 200 and j['version'] == v1 + 2 and j['slot'] == free[4], (st, j)
    trace['steps'].append({'step': 'patch_if_match', 'id': a1['id'], 'statuses': [200, 412, 200]})

    # Concurrent bump makes a fresh If-Match stale.
    a2 = arrived[1]
    v2 = a2['version']
    c.call('POST', '/__control', {'concurrentBumpNextPatch': 1})
    st, h, j = c.call('PATCH', '/v1/parcels/' + a2['id'], {'slot': free[5]},
                      headers={**auth_headers(), 'If-Match': str(v2)})
    assert st == 412 and j['current_version'] == v2 + 1, ('concurrent bump', st, j)
    st, h, j = c.call('PATCH', '/v1/parcels/' + a2['id'], {'slot': free[5]},
                      headers={**auth_headers(), 'If-Match': str(v2 + 1)})
    assert st == 200 and j['version'] == v2 + 2, (st, j)
    trace['steps'].append({'step': 'patch_concurrent_bump', 'id': a2['id'], 'statuses': [412, 200]})

    # PATCH into occupied slot rejected without bumping version.
    a3 = arrived[2]
    st, h, j = c.call('PATCH', '/v1/parcels/' + a3['id'], {'slot': occupied[0]},
                      headers={**auth_headers(), 'If-Match': str(a3['version'])})
    assert st == 409 and j['error']['code'] == 'slot_occupied', (st, j)
    trace['steps'].append({'step': 'patch_slot_occupied', 'id': a3['id'], 'status': 409})

    # Pickup an arrived parcel is rejected.
    a4 = arrived[3]
    st, h, j = c.call('POST', '/v1/parcels/' + a4['id'] + '/pickup',
                      {'pickup_code': a4['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': 'replay-pick-arrived-' + stamp})
    assert st == 409 and j['error']['code'] == 'not_shelved', (st, j)

    # Pickup flow: wrong code 422, first 201, same key 200, other key 409 already_picked.
    s0 = shelved[0]
    wrong = '000000' if s0['pickup_code'] != '000000' else '000001'
    st, h, j = c.call('POST', '/v1/parcels/' + s0['id'] + '/pickup', {'pickup_code': wrong},
                      headers={**auth_headers(), 'Idempotency-Key': 'replay-pick-wrong-' + stamp})
    assert st == 422 and j['error']['code'] == 'bad_pickup_code', (st, j)
    kp0 = 'replay-pick-0-' + stamp
    st, h, j = c.call('POST', '/v1/parcels/' + s0['id'] + '/pickup', {'pickup_code': s0['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': kp0})
    assert st == 201 and j['parcel']['state'] == 'picked', (st, j)
    st, h, j = c.call('POST', '/v1/parcels/' + s0['id'] + '/pickup', {'pickup_code': s0['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': kp0})
    assert st == 200 and j['parcel']['id'] == s0['id'], ('pickup replay', st, j)
    st, h, j = c.call('POST', '/v1/parcels/' + s0['id'] + '/pickup', {'pickup_code': s0['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': 'replay-pick-0b-' + stamp})
    assert st == 409 and j['error']['code'] == 'already_picked', (st, j)
    trace['steps'].append({'step': 'pickup_idempotent', 'id': s0['id'], 'statuses': [422, 201, 200, 409]})

    # 429 with Retry-After then same key success.
    s1 = shelved[1]
    kp1 = 'replay-pick-1-' + stamp
    c.call('POST', '/__control', {'rateLimit': {'endpoint': 'pickup', 'count': 1, 'retryAfter': 0}})
    st, h, j = c.call('POST', '/v1/parcels/' + s1['id'] + '/pickup', {'pickup_code': s1['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': kp1})
    assert st == 429 and hget(h, 'retry-after') == '0', ('rate limit', st, h)
    time.sleep(0.05)
    st, h, j = c.call('POST', '/v1/parcels/' + s1['id'] + '/pickup', {'pickup_code': s1['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': kp1})
    assert st == 201 and j['parcel']['state'] == 'picked', ('rate limit retry', st, j)
    trace['steps'].append({'step': 'pickup_429_retry_same_key', 'id': s1['id'], 'statuses': [429, 201]})

    # Dropped pickup response: query detail, then replay same key.
    s2 = shelved[2]
    kp2 = 'replay-pick-2-' + stamp
    c.call('POST', '/__control', {'drop': {'endpoint': 'pickup', 'count': 1}})
    dropped = False
    try:
        c.call('POST', '/v1/parcels/' + s2['id'] + '/pickup', {'pickup_code': s2['pickup_code']},
               headers={**auth_headers(), 'Idempotency-Key': kp2})
    except Exception:
        dropped = True
    assert dropped, 'expected dropped pickup response'
    st, h, detail = c.call('GET', '/v1/parcels/' + s2['id'], headers=auth_headers())
    assert st == 200 and detail['state'] == 'picked', ('pickup detail after drop', st, detail)
    st, h, j = c.call('POST', '/v1/parcels/' + s2['id'] + '/pickup', {'pickup_code': s2['pickup_code']},
                      headers={**auth_headers(), 'Idempotency-Key': kp2})
    assert st == 200 and j['parcel']['id'] == s2['id'], ('pickup drop replay', st, j)
    trace['steps'].append({'step': 'pickup_drop_then_replay', 'id': s2['id'], 'statuses': ['dropped', 200]})

    st, h, state = c.call('GET', '/__state')
    assert st == 200
    trace['final_state'] = state
    trace['steps'].append({'step': 'final_state', 'parcels': len(state['parcels'])})

    # Latency baseline: 20 sequential list requests against the local mock.
    perf_n = 20
    perf_start = time.time()
    for _ in range(perf_n):
        st, h, j = c.call('GET', '/v1/parcels?state=shelved', headers=auth_headers())
        assert st == 200
    perf_total_ms = (time.time() - perf_start) * 1000.0
    trace['perf'] = {
        'requests': perf_n,
        'total_ms': round(perf_total_ms, 1),
        'avg_ms': round(perf_total_ms / perf_n, 1),
        'bound_avg_ms': 500,
    }
    trace['steps'].append({'step': 'perf_baseline', 'requests': perf_n, 'avg_ms': trace['perf']['avg_ms']})

    with open(args.out, 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(trace, fh, ensure_ascii=False, indent=2)
    print('REPLAY_OK seed=' + str(trace.get('seed')) + ' steps=' + str(len(trace['steps'])) +
          ' created=' + str(len(trace['created_waybills'])))


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        print('REPLAY_FAIL ' + repr(exc))
        sys.exit(1)