import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 8080);
const SEED_FILE = process.env.SEED_FILE || path.join(__dirname, 'data', 'seed.json');
const LOG_FILE = process.env.LOG_FILE || path.join(__dirname, 'logs', 'requests.jsonl');
const PAGE_SIZE = Number(process.env.PAGE_SIZE || 20);
const TOKEN_TTL = Number(process.env.TOKEN_TTL || 120);
const DEFAULT_STATION = process.env.DEFAULT_STATION || 'NH01';

const seed = JSON.parse(fs.readFileSync(SEED_FILE, 'utf8'));
const clone = (x) => JSON.parse(JSON.stringify(x));
let data = { parcels: clone(seed.parcels), nextNumeric: 700000 };
let idem = new Map();
let faults = {};

fs.mkdirSync(path.dirname(LOG_FILE), { recursive: true });

function logEntry(entry) {
  fs.appendFileSync(LOG_FILE, JSON.stringify(entry) + '\n', 'utf8');
}

function makeToken() {
  const exp = Math.floor(Date.now() / 1000) + TOKEN_TTL;
  return 'demo.' + exp + '.' + crypto.randomBytes(6).toString('hex');
}

function authOk(req) {
  const h = String(req.headers['authorization'] || '');
  const m = /^Bearer demo\.(\d+)\./.exec(h);
  if (!m) return false;
  return Number(m[1]) > Math.floor(Date.now() / 1000);
}

function encodeCursor(offset) {
  return Buffer.from('offset:' + offset, 'utf8').toString('base64url');
}

function decodeCursor(cursor) {
  if (!cursor) return 0;
  try {
    const raw = Buffer.from(cursor, 'base64url').toString('utf8');
    const m = /^offset:(\d+)$/.exec(raw);
    if (!m) return null;
    return Number(m[1]);
  } catch (_) {
    return null;
  }
}

function occupantOf(slot, excludeId) {
  return data.parcels.find((p) => p.slot === slot && p.state === 'shelved' && p.id !== excludeId) || null;
}

function consumeRateLimit(endpoint) {
  const rl = faults.rateLimit;
  if (!rl || rl.endpoint !== endpoint || !(Number(rl.count) > 0)) return null;
  rl.count = Number(rl.count) - 1;
  return Number.isFinite(Number(rl.retryAfter)) ? Number(rl.retryAfter) : 1;
}

function consumeFail(endpoint) {
  const f = faults.fail503;
  if (!f || f.endpoint !== endpoint || !(Number(f.count) > 0)) return false;
  f.count = Number(f.count) - 1;
  return true;
}

function stationForSlot(slot) {
  const prefix = String(slot || '').charAt(0).toUpperCase();
  const idx = Math.floor('ABCDEFGH'.indexOf(prefix) / 2);
  if (idx < 0 || idx > 3) return DEFAULT_STATION;
  return 'NH0' + (idx + 1);
}

function consumeDrop(endpoint) {
  const drop = faults.drop;
  if (!drop || drop.endpoint !== endpoint || !(Number(drop.count) > 0)) return false;
  drop.count = Number(drop.count) - 1;
  return true;
}

function parcelSummary(p) {
  if (!p) return null;
  return {
    id: p.id,
    waybill: p.waybill,
    state: p.state,
    slot: p.slot,
    version: p.version,
    pickup_code: p.pickup_code,
    station: p.station,
  };
}

async function route(req, url, body, entry) {
  const p = url.pathname;
  const method = req.method;

  if (p === '/health' && method === 'GET') {
    return { status: 200, payload: { ok: true, seed: seed.seed, seed_file: path.basename(SEED_FILE), page_size: PAGE_SIZE, parcels: data.parcels.length } };
  }
  if (p === '/__control' && method === 'POST') {
    const patch = (body && body.set) || body || {};
    if (patch.reset) {
      data = { parcels: clone(seed.parcels), nextNumeric: 700000 };
      idem = new Map();
      faults = {};
    } else {
      faults = Object.assign({}, faults, patch);
      if (typeof patch.delayMs === 'number') faults.delayMs = patch.delayMs;
    }
    return { status: 200, payload: { ok: true, faults } };
  }
  if (p === '/__state' && method === 'GET') {
    return { status: 200, payload: { parcels: clone(data.parcels), faults, seed: seed.seed } };
  }
  if (!p.startsWith('/v1/')) {
    return { status: 404, payload: { error: { code: 'not_found', message: 'unknown path' } } };
  }
  if (p === '/v1/auth/refresh' && method === 'POST') {
    return { status: 200, payload: { access_token: makeToken(), expires_in: TOKEN_TTL, token_type: 'Bearer' } };
  }
  if (!authOk(req)) {
    return { status: 401, payload: { error: { code: 'unauthorized', message: 'missing or expired bearer token' } } };
  }

  let endpoint = '';
  if (p === '/v1/parcels' && method === 'GET') endpoint = 'list';
  else if (p === '/v1/parcels/intake' && method === 'POST') endpoint = 'intake';
  else if (/^\/v1\/parcels\/[^/]+\/pickup$/.test(p) && method === 'POST') endpoint = 'pickup';

  const rl = consumeRateLimit(endpoint);
  if (rl !== null) {
    return {
      status: 429,
      payload: { error: { code: 'rate_limited', message: 'too many requests', retry_after: rl } },
      headers: { 'Retry-After': String(rl) },
    };
  }

  if (consumeFail(endpoint)) {
    return { status: 503, payload: { error: { code: 'service_unavailable', message: 'mock injected 503' } } };
  }

  if (typeof faults.delayMs === 'number' && faults.delayMs > 0) {
    await new Promise((resolve) => setTimeout(resolve, faults.delayMs));
  }

  if (p === '/v1/parcels' && method === 'GET') {
    const state = url.searchParams.get('state') || '';
    const q = (url.searchParams.get('q') || '').trim().toLowerCase();
    let list = data.parcels.filter((x) => (!state || x.state === state));
    if (q) {
      list = list.filter((x) =>
        x.waybill.toLowerCase().includes(q) ||
        String(x.slot || '').toLowerCase() === q ||
        String(x.pickup_code || '').includes(q));
    }
    list.sort((a, b) => a.station.localeCompare(b.station) || a.waybill.localeCompare(b.waybill));
    const offset = decodeCursor(url.searchParams.get('cursor'));
    if (offset === null) {
      return { status: 400, payload: { error: { code: 'bad_cursor', message: 'invalid cursor' } } };
    }
    const page = list.slice(offset, offset + PAGE_SIZE);
    if (faults.reorder === true) page.reverse();
    const next = offset + PAGE_SIZE < list.length ? encodeCursor(offset + PAGE_SIZE) : null;
    const payload = { items: page, next_cursor: next };
    const bodyText = JSON.stringify(payload);
    const etag = '"' + crypto.createHash('sha1').update(bodyText).digest('hex').slice(0, 16) + '"';
    if (req.headers['if-none-match'] && req.headers['if-none-match'] === etag) {
      return { status: 304, payload: null, headers: { ETag: etag } };
    }
    entry.page_waybills = page.map((x) => x.waybill);
    entry.next_cursor = next;
    entry.etag = etag;
    return { status: 200, payload, headers: { ETag: etag } };
  }

  const detailMatch = /^\/v1\/parcels\/([^/]+)$/.exec(p);
  if (detailMatch && method === 'GET') {
    const id = decodeURIComponent(detailMatch[1]);
    const parcel = data.parcels.find((x) => x.id === id);
    if (!parcel) return { status: 404, payload: { error: { code: 'not_found', message: 'parcel not found' } } };
    return { status: 200, payload: parcel };
  }

  if (detailMatch && method === 'PATCH') {
    const id = decodeURIComponent(detailMatch[1]);
    const parcel = data.parcels.find((x) => x.id === id);
    if (!parcel) return { status: 404, payload: { error: { code: 'not_found', message: 'parcel not found' } } };
    const ifMatch = req.headers['if-match'];
    if (ifMatch === undefined) {
      return { status: 428, payload: { error: { code: 'precondition_required', message: 'If-Match header required' } } };
    }
    if (Number(faults.concurrentBumpNextPatch || 0) > 0) {
      faults.concurrentBumpNextPatch = Number(faults.concurrentBumpNextPatch) - 1;
      parcel.version += 1;
      return {
        status: 412,
        payload: {
          error: { code: 'version_conflict', message: 'parcel changed concurrently' },
          current_version: parcel.version,
          parcel: parcelSummary(parcel),
        },
      };
    }
    if (Number(ifMatch) !== parcel.version) {
      return {
        status: 412,
        payload: {
          error: { code: 'version_conflict', message: 'If-Match is stale' },
          current_version: parcel.version,
          parcel: parcelSummary(parcel),
        },
      };
    }
    if (parcel.state === 'returned' || parcel.state === 'transferred') {
      return { status: 409, payload: { error: { code: 'not_writable', message: 'parcel is returned or transferred' } } };
    }
    if (parcel.state === 'picked') {
      return { status: 409, payload: { error: { code: 'already_picked', message: 'parcel already picked' } } };
    }
    if (!body || typeof body !== 'object') {
      return { status: 400, payload: { error: { code: 'bad_request', message: 'json body required' } } };
    }
    if (Object.prototype.hasOwnProperty.call(body, 'slot')) {
      const slot = body.slot;
      if (slot !== null && (typeof slot !== 'string' || !/^[A-H]-\d{2}$/.test(slot))) {
        return { status: 422, payload: { error: { code: 'invalid_slot', message: 'slot must match A-01..B-08' } } };
      }
      if (slot) {
        const occ = occupantOf(slot, parcel.id);
        if (occ) {
          return {
            status: 409,
            payload: { error: { code: 'slot_occupied', message: 'slot is occupied', occupant: { waybill: occ.waybill, id: occ.id } } },
          };
        }
      }
      parcel.slot = slot;
      if (slot) parcel.state = 'shelved';
    }
    parcel.version += 1;
    parcel.updated_at = new Date().toISOString();
    return { status: 200, payload: parcel };
  }

  if (p === '/v1/parcels/intake' && method === 'POST') {
    const key = req.headers['idempotency-key'];
    if (!key) return { status: 400, payload: { error: { code: 'missing_idempotency_key', message: 'Idempotency-Key header required' } } };
    if (!body || typeof body.waybill !== 'string') {
      return { status: 400, payload: { error: { code: 'bad_request', message: 'waybill is required' } } };
    }
    const waybill = body.waybill.trim();
    if (!/^[A-Z0-9-]{4,24}$/.test(waybill)) {
      return { status: 422, payload: { error: { code: 'invalid_waybill', message: 'waybill must be 4-24 uppercase alphanumerics or dash' } } };
    }
    const bodyHash = crypto.createHash('sha1').update(JSON.stringify(body)).digest('hex');
    const seen = idem.get(key);
    if (seen) {
      if (seen.scope !== 'intake' || seen.bodyHash !== bodyHash) {
        return { status: 422, payload: { error: { code: 'idempotency_mismatch', message: 'key reused with different request' } } };
      }
      entry.replay = true;
      return { status: seen.status === 201 ? 200 : seen.status, payload: seen.body };
    }
    const existing = data.parcels.find((x) => x.waybill === waybill);
    if (existing) {
      const payload = { parcel: existing, replayed: false };
      idem.set(key, { scope: 'intake', bodyHash, status: 200, body: payload });
      return { status: 200, payload };
    }
    const slot = body.slot || null;
    if (slot !== null && (typeof slot !== 'string' || !/^[A-H]-\d{2}$/.test(slot))) {
      return { status: 422, payload: { error: { code: 'invalid_slot', message: 'slot must match A-01..B-08' } } };
    }
    if (slot) {
      const occ = occupantOf(slot, null);
      if (occ) {
        return {
          status: 409,
          payload: { error: { code: 'slot_occupied', message: 'slot is occupied', occupant: { waybill: occ.waybill, id: occ.id } } },
        };
      }
    }
    const id = 'P-' + String(data.parcels.length + 1).padStart(4, '0');
    const code = String(100000 + (data.nextNumeric++ % 900000));
    const parcel = {
      id,
      waybill,
      state: slot ? 'shelved' : 'arrived',
      slot,
      pickup_code: code,
      version: 1,
      station: slot ? stationForSlot(slot) : (typeof body.station === 'string' ? body.station : DEFAULT_STATION),
      updated_at: new Date().toISOString(),
    };
    data.parcels.push(parcel);
    const payload = { parcel, replayed: false };
    idem.set(key, { scope: 'intake', bodyHash, status: 201, body: payload });
    const dropped = consumeDrop('intake');
    return { status: 201, payload, dropAfterProcess: dropped };
  }

  const pickupMatch = /^\/v1\/parcels\/([^/]+)\/pickup$/.exec(p);
  if (pickupMatch && method === 'POST') {
    const id = decodeURIComponent(pickupMatch[1]);
    const key = req.headers['idempotency-key'];
    if (!key) return { status: 400, payload: { error: { code: 'missing_idempotency_key', message: 'Idempotency-Key header required' } } };
    if (!body || body.pickup_code === undefined) {
      return { status: 400, payload: { error: { code: 'bad_request', message: 'pickup_code is required' } } };
    }
    const bodyHash = crypto.createHash('sha1').update(JSON.stringify(body)).digest('hex');
    const seen = idem.get(key);
    if (seen) {
      if (seen.scope !== 'pickup:' + id || seen.bodyHash !== bodyHash) {
        return { status: 422, payload: { error: { code: 'idempotency_mismatch', message: 'key reused with different request' } } };
      }
      entry.replay = true;
      return { status: 200, payload: seen.body };
    }
    const parcel = data.parcels.find((x) => x.id === id);
    if (!parcel) return { status: 404, payload: { error: { code: 'not_found', message: 'parcel not found' } } };
    if (parcel.state === 'picked') {
      return { status: 409, payload: { error: { code: 'already_picked', message: 'parcel already picked' } } };
    }
    if (parcel.state === 'returned' || parcel.state === 'transferred') {
      return { status: 409, payload: { error: { code: 'not_writable', message: 'parcel is returned or transferred' } } };
    }
    if (parcel.state !== 'shelved') {
      return { status: 409, payload: { error: { code: 'not_shelved', message: 'parcel is not shelved yet' } } };
    }
    if (String(body.pickup_code) !== String(parcel.pickup_code)) {
      return { status: 422, payload: { error: { code: 'bad_pickup_code', message: 'pickup code does not match' } } };
    }
    parcel.state = 'picked';
    parcel.version += 1;
    parcel.updated_at = new Date().toISOString();
    const payload = { parcel };
    idem.set(key, { scope: 'pickup:' + id, bodyHash, status: 201, body: payload });
    const dropped = consumeDrop('pickup');
    return { status: 201, payload, dropAfterProcess: dropped };
  }

  return { status: 404, payload: { error: { code: 'not_found', message: 'unknown endpoint' } } };
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://mock.local');
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const rawBody = Buffer.concat(chunks).toString('utf8');
  let body = null;
  let bodyError = false;
  if (rawBody) {
    try {
      body = JSON.parse(rawBody);
    } catch (_) {
      bodyError = true;
    }
  }
  const entry = {
    ts: new Date().toISOString(),
    method: req.method,
    path: url.pathname,
    query: Object.fromEntries(url.searchParams.entries()),
    auth_present: Boolean(req.headers['authorization']),
    idem_key: req.headers['idempotency-key'] || null,
    if_match: req.headers['if-match'] || null,
    page_waybills: null,
    next_cursor: null,
    etag: null,
    error_code: null,
    status: 0,
    dropped: false,
  };
  if (bodyError) {
    entry.status = 400;
    entry.error_code = 'invalid_json';
    logEntry(entry);
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: { code: 'invalid_json', message: 'invalid json body' } }));
    return;
  }
  try {
    const result = await route(req, url, body, entry);
    if (result.payload && result.payload.error) entry.error_code = result.payload.error.code;
    if (result.payload && result.payload.parcel && !entry.page_waybills) {
      entry.parcel = parcelSummary(result.payload.parcel);
    } else if (result.payload && result.payload.waybill) {
      entry.parcel = parcelSummary(result.payload);
    }
    if (result.payload && typeof result.payload.replayed === 'boolean') entry.replayed = result.payload.replayed;
    entry.status = result.status;
    entry.dropped = Boolean(result.dropAfterProcess);
    if (result.payload && result.payload.error && result.payload.error.occupant) {
      entry.occupant = result.payload.error.occupant;
    }
    if (result.payload && result.payload.current_version) entry.current_version = result.payload.current_version;
    logEntry(entry);
    if (result.dropAfterProcess) {
      if (res.socket) res.socket.destroy();
      return;
    }
    const headers = Object.assign({ 'Content-Type': 'application/json; charset=utf-8' }, result.headers || {});
    res.writeHead(result.status, headers);
    if (result.status === 304 || result.payload === null) {
      res.end();
    } else {
      res.end(JSON.stringify(result.payload));
    }
  } catch (err) {
    entry.status = 500;
    entry.error_code = 'mock_internal_error';
    logEntry(entry);
    res.writeHead(500, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: { code: 'mock_internal_error', message: String(err && err.message ? err.message : err) } }));
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log('MOCK_READY port=' + PORT + ' seed=' + seed.seed + ' parcels=' + data.parcels.length + ' page_size=' + PAGE_SIZE);
});

function shutdown() {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 500).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);