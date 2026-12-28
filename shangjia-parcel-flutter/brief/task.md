# 《上架》社区驿站包裹入库取件台 · Flutter 移动端接口联调题

## 场景

「南禾驿站」是一个虚构的社区包裹代收点。值守员在值班手机上使用 Flutter App「南禾驿站值守台」：
到件扫码入库、指派货架格口（格口编码 A/B/C/D/E/F/G/H + -01..-08，共 64 个，跨站唯一）、
按取件码核销出库。系统有一个本地 mock API（mock-express/），提供列表、详情、令牌刷新、
入库、出库与 If-Match 更新接口。数据全部合成：4 个站点、3 名值守员、96 件包裹，无真实面单、
手机号、支付或客户数据。

初始工程 workspace/ 只有内存演示（见 workspace/README.md）：列表不是接口返回，搜索只筛当前页；
同一运单扫两次会建两件；出库只删本地行；关页/杀进程后待提交记录、扫描值与格口选择全丢。

## 你需要完成

在 workspace/ 基础上把「南禾驿站值守台」接到 mock API，满足三轮反馈（feedback-r1..r3.md）
和 openapi.yaml 的契约。允许重构数据层与界面，但必须保留已有功能：搜索、状态筛选、详情、
首次入库与出库的基本操作路径。

### 接口契约（摘要，完整见 openapi.yaml）

- GET /v1/parcels?state=&q=&cursor= → items + next_cursor，带 ETag；If-None-Match 命中返回 304。
- GET /v1/parcels/{id} → 包裹详情。
- POST /v1/auth/refresh → access_token + expires_in；业务请求在 Authorization 头携带 Bearer 令牌。
- POST /v1/parcels/intake，头 Idempotency-Key，体 {waybill, slot?}：
  新件 201；同运单已存在返回 200 原记录；格口被占 409 slot_occupied（error.occupant 给出占用件）。
- POST /v1/parcels/{id}/pickup，头 Idempotency-Key，体 {pickup_code}：
  首成功 201，同键重放 200；已取 409 already_picked；错码 422 bad_pickup_code。
- PATCH /v1/parcels/{id}，头 If-Match: <version>，体 {slot}：
  成功 200；版本不符 412 且响应带 current_version；已退回/转件 409 not_writable。
- 429 带 Retry-After 头；503 为暂时不可用。

### 三轮要求

r1（列表与鉴权）：真实列表与详情；游标翻页并按运单号去重；搜索/切状态时旧请求的响应不得覆盖新筛选；
令牌剩余 30 秒内刷新且并发调用只发一次刷新；303/缓存复用；旧筛选、详情仍可用。

r2（入库与出库）：入库扫码防重（同运单二次入库返回原记录）；格口被占显示占用件并保留扫描值；
出库校验取件码，缺码/错码禁用确认；弱网按 Retry-After 只核销一次（同一幂等键）；409 已被取件
不得显示成功；412 更新 version 并保留草稿；已退回/转件不可回写。

r3（持久化与恢复）：断网/杀进程后保留已扫到件、格口选择与待提交幂等键，重启可续提；
超时/丢回包先查后补（先查列表或详情，再决定重放同一幂等键，不产生第二条记录）；
重启恢复后旧筛选、详情与首次入库仍可用。

## 验收

- 独立 verifier（verifier/）以语义控件、HTTP 日志与 JSON 断言验证；不得修改 verifier 来让自己的实现通过。
- 正确实现须通过全部功能与回归用例；不完整实现或规避（如失败也显示成功）会被断言杀死。
- 运行方式见 shangjia-parcel-flutter/README.md 与各目录 README。

## 约束

- 不接真实快递系统；不引入真实个人数据、生产凭证或付费服务。
- 只在提供的 mock 契约内开发；不要修改 mock 服务端代码来绕过错误路径。
- 保持离线可运行：不新增必须联网的平台插件。