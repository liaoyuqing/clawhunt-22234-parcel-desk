# 《上架》社区驿站包裹入库取件台 · Flutter 移动端接口联调题包

本文是 pid 22234 题包 shangjia-parcel-flutter 的总说明。场景为虚构的「南禾驿站」：
值守员用 Flutter App 到件扫码入库、指派货架格口、按取件码核销出库。任务数据全部合成
（seed 13221：4 个站点、3 名值守员、96 件包裹、64 个格口），不含真实面单、手机号、
支付信息、生产凭证或个人隐私。

## 目录

| 路径 | 内容 |
|---|---|
| brief/task.md | 做题者任务说明（场景、契约摘要、三轮要求、验收、约束） |
| brief/feedback-r1.md / r2 / r3 | 三轮反馈（列表与鉴权 / 入库与出库 / 持久化与恢复） |
| openapi.yaml | mock API 契约（列表/详情/刷新/入库/出库/PATCH、错误与幂等语义） |
| workspace/ | 初始工程（内存演示版，带已知缺陷；demo_smoke_test 可启动） |
| solution/ | 参考解（Flutter 3.24.5 / Dart 3.5.4；SQLite KV 本地存储） |
| verifier/ | 独立 verifier：16 个 Flutter widget 测试 + Python 回放驱动 + 独立 oracle + run.py/run.sh |
| mock-express/ | 零依赖 Node.js mock API（游标/ETag304/幂等键/If-Match/故障注入/请求日志） |
| tools/gen_seed.py | 确定性合成数据生成器（--seed） |
| tools/check_package.py | 结构、数据与卫生检查（PACKAGE_OK） |
| tools/check_provenance.py | 来源表哈希与授权声明检查（PROVENANCE_OK） |
| tools/check_mutants.py | 8 个行为变异体测试（MUTANTS_KILLED 8/8） |
| tools/gen_docs.py | 生成 PROVENANCE.md 与 MANIFEST.md |
| scripts/verify.py / verify.sh | 两次冷启动复现验证（REPRODUCIBLE，scope 见内文） |
| verification/ | 真实运行日志、报告、oracle 结果、变异体日志 |
| Dockerfile | 测试镜像声明（仅 Flutter 测试 + Node/Python，不含 Android SDK/模拟器；未在本机构建） |
| PROVENANCE.md / MANIFEST.md | 逐文件作者/来源/许可/SHA-256 与清单 |
| .gitattributes | 固定文本文件 LF（根目录与包根各一份），保证 Windows 默认 clone 哈希一致 |

## 环境

- Flutter 3.24.5（Dart 3.5.4），本包在 Windows 上用官方 SDK 实跑
- Node.js 18+（本机 v22.22.2）
- Python 3.9+（本机 3.11.9）

## 快速开始

    cd shangjia-parcel-flutter
    python tools/gen_seed.py --seed 13221
    node mock-express/server.mjs

mock 默认监听 8080 端口；环境变量 PORT / SEED_FILE / LOG_FILE / PAGE_SIZE / TOKEN_TTL 可调。
App 的 API_BASE 通过 --dart-define 指定（Android 模拟器访问宿主机使用模拟器约定别名）。
启动命令与地址写法见 mock-express/README.md 与各目录 README。

参考解与独立 verifier：

    cd solution && flutter pub get && flutter test
    cd ../verifier && flutter pub get && flutter test

接口级回放与 oracle（无需 Flutter，可单独运行）：

    python verifier/replay.py --base-url <mock 地址> --out verification/replay-13221.json
    python verifier/oracle.py --seed mock-express/data/seed.json --log <mock 日志> \
        --trace verification/replay-13221.json --out verification/oracle-13221.json

一键验证（Flutter 测试 + 公开 seed 13221 与隐藏 seed 99007 的回放/oracle）：

    python verifier/run.py
    python scripts/verify.py        # 两次冷启动并输出 REPRODUCIBLE

## 实测结果（本机 Windows，日志在 verification/）

- 参考解自身测试：+2 All tests passed（verification/flutter-solution.log）
- 独立 verifier：+16 All tests passed（verification/flutter-verifier.log）
- 接口回放：REPLAY_OK seed=13221 steps=21 created=3；隐藏 seed 99007 同样通过
- 独立 oracle：ORACLE_OK checks=21（两个 seed 均通过；verification/oracle-13221.json、oracle-99007.json）
- 变异体：MUTANTS_KILLED 8/8（verification/mutants.log）
- 第二正确实现 alt_b：16/16 通过（verification/alt_b.log，ALT_B_OK）
- 初始 workspace 反向对照：verifier 下失败（verification/workspace-verifier.log，WORKSPACE_FAILS_AS_EXPECTED）
- 包检查：PACKAGE_OK checks=45（verification/package.log）
- 来源检查：PROVENANCE_OK rows=74（verification/provenance.log；.flutter-plugins 与 .flutter-plugins-dependencies 等 pub get 生成物不入库不入哈希表）；仓库根与包根 .gitattributes 固定 LF（Windows 默认 clone 哈希仍成立）
- 静态分析：solution 与 workspace 为 0 error / 0 warning（仅 info 级风格提示），verifier No issues found（verification/analyze-*.log，均 --no-fatal-infos 退出码 0）
- 冷启动复现：REPRODUCIBLE（verification/cold-start.log）

上述数值以 verification/ 下真实日志与 report.json 为准；若日志与本节文字不一致，以日志为准。

## 验收与证据对应

- AC1 完整题包：brief/、workspace/、solution/、verifier/、mock-express/、tools/ 与 PROVENANCE/MANIFEST 齐全；check_package.py 输出 PACKAGE_OK。
- AC2 独立启动稳定复现：gen_seed --seed 13221 确定性生成；mock 零依赖启动；Flutter 参考解与 verifier 真实运行；scripts/verify.py 两次冷启动摘要一致输出 REPRODUCIBLE。
- AC3 独立 verifier：verifier/test 下 16 个用例用语义控件、HTTP 兜底替身和状态断言；verifier/oracle.py 从 mock 日志与回放记录复算游标页、幂等键、格口占用、锁定态与错误路径；覆盖功能与回归，并有 20 次列表请求的本地延迟基线（平均 < 500ms）。
- AC4 不完整/规避不通过、不同正确实现通过：workspace 初始工程在 verifier 下失败（verification/workspace-verifier.log）；8 个行为变异体逐个被杀死（verification/mutants.log，MUTANTS_KILLED 8/8）；第二正确实现 verification/alt_b/（ValueNotifier 不可变快照 + 单文档缓存/待提交 + Future 单飞刷新）通过同一 verifier 16/16（verification/alt_b.log，ALT_B_OK）。
- AC5 来源与授权：PROVENANCE.md 逐文件哈希与声明，seed 全合成，无真实数据/凭证/隐私；原创内容许可 CC-BY-4.0（数据 CC0-1.0），授权 AI 训练评测、改写加工及再分发。

## 已明确的范围与限制（如实）

- 已真实执行：Flutter 3.24.5 的 Dart 单元测试与 widget 测试（solution 2 个冒烟 + verifier 16 个），Node mock 与 Python 回放/oracle（公开与隐藏 seed），包/来源检查，变异体测试。
- 未执行/未交付：Android APK、Android SDK/Gradle 构建、API 35 headless 模拟器、integration_test、真机、Docker 镜像构建。本机没有 Android SDK/模拟器，且未下载大型 Android 工具链；Dockerfile 仅为测试镜像声明，未构建。正文与证据不把这些写成已跑。
- 初始 workspace 只做 Flutter analyze/demo smoke 层面的验证；其业务缺陷由任务说明与 verifier 的初始失败证明确认，不声称 workspace 全绿。
- 参考解在 App 运行时使用 SQLite KV（sqflite）；widget 测试通过 LocalStore 接口注入 MemoryLocalStore 驱动同一业务逻辑，SQLite 适配器只参与编译/分析，未在设备上运行。
- 提案中的 alt_b 与耗时基线均已交付：alt_b 位于 verification/alt_b/ 并通过 16/16；回放 oracle 含 20 次列表请求的本地延迟基线，实测平均 8.2ms、阈值 500ms（oracle-13221.json）。
- 独立 verifier 由同一交付 AI 以独立测试作者视角编写，与参考实现代码路径分离（不读 App 内部状态，不共享业务类）；没有第二位人工签署。这是单代理交付的如实说明。