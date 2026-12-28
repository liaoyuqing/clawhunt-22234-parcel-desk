# mock-express — 南禾驿站 mock API

零依赖 Node.js 服务，所有数据来自 tools/gen_seed.py 生成的合成数据。

## 启动

    python tools/gen_seed.py --seed 13221
    node mock-express/server.mjs

环境变量：PORT（默认 8080）、SEED_FILE、LOG_FILE、PAGE_SIZE、TOKEN_TTL、DEFAULT_STATION。

## 接口

- GET /health
- POST /v1/auth/refresh
- GET /v1/parcels?state=&q=&cursor= （游标分页，ETag/304）
- GET /v1/parcels/{id}
- POST /v1/parcels/intake （Idempotency-Key；新件 201，重复 200，格口占用 409）
- POST /v1/parcels/{id}/pickup （Idempotency-Key；首成功 201，同键重放 200，已取 409）
- PATCH /v1/parcels/{id} （If-Match；版本不符 412，已退回/转件 409）

## 故障注入（控制接口，仅用于联调）

POST /__control，JSON 形如：

    {"rateLimit": {"endpoint": "pickup", "count": 1, "retryAfter": 0}}
    {"drop": {"endpoint": "intake", "count": 1}}
    {"concurrentBumpNextPatch": 1}
    {"delayMs": 300}
    {"reset": true}

GET /__state 返回当前服务端数据（不用于 App，仅验收/回放）。

请求日志以 JSONL 追加到 mock-express/logs/requests.jsonl，不含授权令牌原文。
