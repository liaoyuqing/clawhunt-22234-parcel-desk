# verifier/REVIEW.md · 独立 verifier 复核说明

- 复核对象：solution/ 参考解、verification/alt_b/ 第二正确实现、workspace/ 初始缺陷工程（反向对照）。
- 复核角色：本 verifier 由交付 AI 以独立测试作者视角编写，与参考解业务实现代码路径分离；用例不读取 App 私有字段、内部存储 key 或调用业务类方法，只通过界面语义控件、HTTP 层记录与 JSON 断言。没有第二位人工签署——这是单代理交付的如实说明。
- 复核结论：参考解 16/16 通过；alt_b 16/16 通过；初始 workspace 在 verifier 下失败（符合预期）；8 个行为变异体逐个被杀死（MUTANTS_KILLED 8/8，见 verification/mutants.log）；真实 mock 回放 + 独立 oracle 在 seed 13221 与隐藏 seed 99007 上 ORACLE_OK checks=21。

## 一、验证边界与断言面

- Flutter 层：flutter test（Flutter 3.24.5 / Dart 3.5.4）运行 16 个 widget 测试。App 的 HTTP 客户端注入 MockClient 测试替身（FakeBackend），完整记录每个请求的方法、路径、查询串、幂等键、If-Match、请求体与响应状态，测试同时断言界面语义（Key 定位控件、Text 文案、按钮禁用状态、下拉值、扫描框值）与 HTTP 请求序列。
- 接口层：Python 回放驱动 verifier/replay.py 只通过 HTTP 访问真实 mock-express（不导入 App），覆盖公开 seed 13221 与隐藏 seed 99007（W+R 不硬编码 seed 数据，运单号按时间生成、包裹由 API 列表发现）。
- 独立 oracle：verifier/oracle.py 只读 mock 的 JSONL 请求日志、回放轨迹与 seed 文件，不读 App 内部状态；复算游标页集合、幂等键、格口占用、锁定态等不变量。
- 性能基线：回放最后顺序发起 20 次列表 GET，记录平均耗时并断言 <= 500ms（本地 mock，平均约 2-10ms；实测值见 oracle-*.json 中 perf_baseline_met 的 detail）。这是本地接口延迟基线，不是生产 SLA。

## 二、16 个 Flutter 用例与覆盖

| 文件 | 用例 | 对应要求 |
|---|---|---|
| session_cache_test.dart | 启动列表与立即刷新并发时只发生 1 次令牌刷新 | r1/r3 单飞刷新与首次加载 |
| session_cache_test.dart | 刷新列表带 ETag，304 复用缓存不清空页面 | r1 |
| session_cache_test.dart | 详情按钮走 GET /v1/parcels/{id} 并显示版本 | r1 详情回归 |
| search_paging_test.dart | 旧搜索响应晚到不能覆盖新搜索（随后点选格口强制重建暴露静默覆盖） | r1 |
| search_paging_test.dart | 旧状态筛选响应晚到不能覆盖新筛选 | r1 |
| search_paging_test.dart | 跨页重复运单只显示一次且游标链终止 | r1 去重 |
| intake_test.dart | 新件只创建一次；同运单重扫显示重复入库且不新增 | r2 |
| intake_test.dart | 格口被占显示占用件并保留扫描值/格口，两次 POST 复用同一幂等键 | r2 |
| intake_test.dart | PATCH 412 更新版本并保留草稿，第二次以新 If-Match 成功，POST 同键 | r2/r3 |
| intake_test.dart | 入库丢回包先查后补，只创建一件，显示重复入库 | r3 |
| intake_test.dart | 已退回包裹入库不触发 PATCH、不改状态 | r2/r3 |
| pickup_test.dart | 缺码/错码禁用确认；正确取件码才核销并显示成功 | r2 |
| pickup_test.dart | 429 Retry-After 后同幂等键重试，只成功一次 | r2 |
| pickup_test.dart | 409 already_picked 不显示成功，显示已被取件并移除 | r2 |
| pickup_test.dart | 出库丢回包后查详情确认，只产生一次 201 | r3 |
| regression_test.dart | 旧筛选/详情/首次入库仍可用；已退回/转件不出现在列表 | r1/r3 回归 |

## 三、oracle 的 21 项检查

- 游标分页：页内无重复、并集等于 seed 的 shelved 集合、页大小（20/最后一页）、游标链终止、日志页与轨迹一致。
- 幂等：同一幂等键至多一次 201 且成功响应包裹 id 一致；每个新运单恰好一次 201 且最终状态仅一件。
- 丢回包：每个 dropped 请求（入库、出库各一次）都被同一幂等键的后续成功请求确认。
- 429：被限流请求后同键成功重试。
- 格口与状态：shelved 格口全局唯一且符合 A-H 编号；picked 保留格口；无重复 waybill/id；picked/shelved 计数守恒；returned/transferred 版本与格口未被改写；最终件数 = seed 96 + 新创建 3。
- 鉴权：所有 /v1 业务请求带鉴权且无 401；发生令牌刷新；日志文本不含授权头原文与平台密钥标记。
- 故障覆盖：错误码 slot_occupied、bad_pickup_code、already_picked、not_writable、version_conflict、not_shelved、rate_limited、service_unavailable 均出现；状态码 200/201/304/409/412/422/429/503 均出现；503 仅故障注入那一次。
- 延迟基线：perf_baseline_met。

## 四、正向、反向与变异体证据

- 正向：参考解 16/16（verification/flutter-verifier.log）；alt_b 16/16（verification/alt_b.log，ALT_B_OK）；参考解自身 2 个单元测试通过。
- 反向：初始 workspace 在 verifier 下失败（verification/workspace-verifier.log，WORKSPACE_FAILS_AS_EXPECTED）。
- 变异体：8 个行为变异逐个在临时副本中应用后运行 verifier，全部由断言失败杀死（verification/mutants.log，MUTANTS_KILLED 8/8）。变异包括：旧响应覆盖新搜索、翻页去重失效、入库重试换键、出库 429 重试换键、412 丢草稿、刷新不单飞、已退回复活、409 已被取件显示为成功。
- 不同正确实现：alt_b 用 ValueNotifier 不可变快照 + Listenable、单文档 pending/draft/cache、共享 Future 的单飞刷新，与参考解的 ChangeNotifier/分键存储/Completer 不同，仍通过同一 verifier（verification/alt_b.log）。

## 五、可复现命令

    python verifier/run.py --flutter <flutter.bat>
    python scripts/verify.py --flutter <flutter.bat>
    python tools/check_alt_b.py --flutter <flutter.bat> --log verification/alt_b.log
    python tools/check_workspace.py --flutter <flutter.bat> --log verification/workspace-verifier.log
    python tools/check_mutants.py --flutter <flutter.bat> --log verification/mutants.log

## 六、已知限制

- 未覆盖 Android APK 安装、API 35 模拟器、integration_test、真机与 SQLite 设备持久化；这些不在本机已执行范围（Windows 无 Android SDK/模拟器）。SQLite 适配器参与编译/分析，widget 测试经 LocalStore 接口注入 MemoryLocalStore 驱动同一业务逻辑。
- 运行时令牌过期（30 秒窗口/401 重试）在测试替身中通过过期时间配置与 401 路径间接覆盖，未做真实 120 秒等待测试。
- 延迟基线只针对本地 mock 顺序 20 次列表请求，不能代表真实网络或 UI 帧率性能。
- 预检与提交由主会话执行；本目录只提供复核证据，不自行提交。

## 七、仓库终态与行尾复现

- 仓库根与包根均含 .gitattributes（* text=auto eol=lf），在 Windows 默认 core.autocrlf=true 下全新 clone 仍得到 LF 工作区，PROVENANCE.md 的文件哈希校验通过（PROVENANCE_OK rows=74；.flutter-plugins 与 .flutter-plugins-dependencies 等 pub get 生成物已排除）。
- 本文件 verifier/REVIEW.md 已纳入包内并进入 MANIFEST/PROVENANCE 哈希表；仓库根 .gitignore 的排除规则仅锚定根目录内部交接文件，不影响本文件。
- 在全新目录 clone 后已实际复跑：python tools/check_package.py（PACKAGE_OK checks=45）、python tools/check_provenance.py（PROVENANCE_OK rows=74）、python scripts/verify.py（REPRODUCIBLE）、solution/verifier flutter test（2/2、16/16）、python tools/check_mutants.py（MUTANTS_KILLED 8/8）。具体日志见仓库 verification/ 与交接 REVIEW。