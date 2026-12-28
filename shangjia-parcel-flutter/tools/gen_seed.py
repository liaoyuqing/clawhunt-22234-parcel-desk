#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Deterministic synthetic seed generator for the Nanhe parcel desk task.

All stations, staff, waybills, shelf slots and pickup codes are fictional and
generated from the numeric seed. No real carrier labels, phone numbers or
customer data are involved.
"""
import argparse
import hashlib
import json
import os
import random
import sys

STATIONS = [
    {"code": "NH01", "name": "南禾里驿站"},
    {"code": "NH02", "name": "望江驿站"},
    {"code": "NH03", "name": "青柳驿站"},
    {"code": "NH04", "name": "云棂驿站"},
]
STAFF = [
    {"id": "S-01", "name": "值守员-甲", "station": "NH01"},
    {"id": "S-02", "name": "值守员-乙", "station": "NH02"},
    {"id": "S-03", "name": "值守员-丙", "station": "NH03"},
]
STATE_COUNTS = [("arrived", 40), ("shelved", 36), ("picked", 12), ("returned", 5), ("transferred", 3)]
SLOT_PREFIXES_BY_STATION = ["AB", "CD", "EF", "GH"]
SLOTS_PER_STATION = 16
BASE_TIME = "2026-12-01T00:00:00Z"


def build_slots_for(station_code):
    idx = int(station_code[-2:]) - 1
    prefixes = SLOT_PREFIXES_BY_STATION[idx]
    slots = []
    for prefix in prefixes:
        for n in range(1, 9):
            slots.append(prefix + "-" + str(n).zfill(2))
    return slots


def generate(seed):
    rng = random.Random(seed)
    stations = [s["code"] for s in STATIONS]
    slots_all = []
    for station_code in stations:
        slots_all.extend(build_slots_for(station_code))
    states = []
    for state, count in STATE_COUNTS:
        states.extend([state] * count)
    rng.shuffle(states)

    # Assign each station the same state mix where possible: 96 = 4 * 24.
    per_station = []
    cursor = 0
    for _ in stations:
        chunk = states[cursor:cursor + 24]
        cursor += 24
        per_station.extend(chunk)

    parcels = []
    used_codes = set()
    for idx, state in enumerate(per_station):
        station = stations[idx // 24]
        seq = (idx % 24) + 1
        waybill = "NH" + str(seed) + station[-2:] + str(seq).zfill(3)
        pid = "P-" + str(idx + 1).zfill(4)
        pickup_code = None
        while pickup_code is None or pickup_code in used_codes:
            pickup_code = str(rng.randint(100000, 999999))
        used_codes.add(pickup_code)
        parcels.append({
            "id": pid,
            "waybill": waybill,
            "state": state,
            "slot": None,
            "pickup_code": pickup_code,
            "version": rng.randint(1, 5),
            "station": station,
            "updated_at": "2026-12-15T08:" + str(idx % 60).zfill(2) + ":00Z",
        })

    # Shelved and picked parcels hold a slot; per station slots are unique.
    for station in stations:
        local = [p for p in parcels if p["station"] == station]
        held = [p for p in local if p["state"] in ("shelved", "picked")]
        pool = build_slots_for(station)
        rng.shuffle(pool)
        for i, p in enumerate(held):
            p["slot"] = pool[i]

    for p in parcels:
        if p["state"] in ("returned", "transferred"):
            p["slot"] = None

    return {
        "seed": int(seed),
        "generated_from": "tools/gen_seed.py",
        "notice": "synthetic data only; every identifier is fictional",
        "base_time": BASE_TIME,
        "page_size": 20,
        "stations": STATIONS,
        "staff": STAFF,
        "slots": {s: build_slots_for(s) for s in stations},
        "parcels": parcels,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--out", default=None)
    args = parser.parse_args()
    here = os.path.dirname(os.path.abspath(__file__))
    out = args.out or os.path.join(os.path.dirname(here), "mock-express", "data", "seed.json")
    data = generate(args.seed)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    text = json.dumps(data, ensure_ascii=False, indent=2, sort_keys=False) + "\n"
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    counts = {}
    for p in data["parcels"]:
        counts[p["state"]] = counts.get(p["state"], 0) + 1
    digest = hashlib.sha256(text.encode("utf-8")).hexdigest()
    print("SEED_OK seed=" + str(args.seed) + " parcels=" + str(len(data["parcels"])) +
          " stations=" + str(len(data["stations"])) + " staff=" + str(len(data["staff"])) +
          " counts=" + json.dumps(counts, sort_keys=True) + " sha256=" + digest)
    print("wrote " + out)


if __name__ == "__main__":
    sys.exit(main())
