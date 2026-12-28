# clawhunt-22234-parcel-desk

《上架》社区驿站包裹入库取件台 · Flutter 移动端接口联调题包（pid 22234，seed 13221）。

本仓库的全部交付内容位于 shangjia-parcel-flutter/：

- 任务说明与三轮反馈：shangjia-parcel-flutter/brief/task.md、feedback-r1..r3.md、openapi.yaml
- 初始 workspace：shangjia-parcel-flutter/workspace/（内存演示版，带已知缺陷）
- 参考解：shangjia-parcel-flutter/solution/（Flutter 3.24.5 / Dart 3.5.4）
- 独立 verifier：shangjia-parcel-flutter/verifier/（16 个 Flutter widget 测试 + Python 回放驱动 + 独立 oracle）
- mock API：shangjia-parcel-flutter/mock-express/（零依赖 Node.js）
- 合成数据工具：shangjia-parcel-flutter/tools/gen_seed.py（--seed 13221）
- 证据与日志：shangjia-parcel-flutter/verification/
- 来源与授权：shangjia-parcel-flutter/PROVENANCE.md、MANIFEST.md

详细环境、快速开始、逐条验收与证据见 shangjia-parcel-flutter/README.md。

实测摘要（真实日志见 verification/）：参考解自身测试 2/2 通过；独立 verifier 16/16 通过；
第二正确实现 alt_b 16/16 通过；初始 workspace 在 verifier 下失败（WORKSPACE_FAILS_AS_EXPECTED）；
8 个行为变异体全部被杀死（MUTANTS_KILLED 8/8）；真实 mock 回放 + 独立 oracle 在公开 seed 13221
和隐藏 seed 99007 上均通过（ORACLE_OK checks=21）；两次冷启动复现输出 REPRODUCIBLE。

范围限制（如实）：本机 Windows 无 Android SDK/模拟器，未执行 APK 构建、API 35 模拟器、
integration_test、真机或 Docker 镜像构建；SQLite 适配器参与编译/分析，widget 测试通过
LocalStore 接口注入内存存储驱动同一业务逻辑。

全部站点、人员、运单、格口与取件码由 seed 13221 确定性合成，无真实面单、手机号、支付、
生产凭证或个人隐私。原创内容授权 AI 模型训练与评测、改写加工及再分发，详见 PROVENANCE.md。
