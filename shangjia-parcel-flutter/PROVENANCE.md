# PROVENANCE.md · 来源与授权说明

本文件逐文件记录 shangjia-parcel-flutter 题包（pid 22234，《上架》南禾驿站包裹入库取件台）的作者、来源、许可、SHA-256 与改动。

## 一、权利与合规声明

- 题面、三轮反馈、OpenAPI 契约、初始工程、参考解、独立 verifier、mock 服务与工具脚本均为本题包原创（AI 辅助编写，作者署 Kestrel Works）。
- 数据由 tools/gen_seed.py --seed 13221 确定性生成：4 个虚构站点、3 名虚构值守员、96 件虚构包裹与 64 个格口；全部为合成数据，无真实面单、生产数据、手机号、支付信息、有效凭证或个人隐私，不接真实快递系统。
- 无第三方代码或素材被复制进仓库；依赖只在 pubspec 中声明并由各自许可证覆盖，不随题包再分发：Flutter/Dart（BSD-3-Clause）、http（BSD-3-Clause）、path（BSD-3-Clause）、flutter_lints（BSD-3-Clause）、sqflite（BSD 系，以包内 LICENSE 为准）、Node.js（MIT）、Python（PSF-2.0）。
- 原创内容许可：文本与代码为 CC-BY-4.0，合成数据为 CC0-1.0；作者明确授权用于 AI 模型训练与评测、改写加工及再分发。
- 说明：本包是真实来源的合成题包，不冒称来自任何真实客户生产项目；未使用或包含任何平台密钥、授权头或真实客户隐私。
- 自引用规则：PROVENANCE.md 与 MANIFEST.md 本身不列入哈希表（避免循环依赖）；verification/ 下的实测日志与报告是运行产物，不由本表固定哈希（verification/alt_b/ 为第二正确实现源码，已纳入哈希表）；日志内容与正文引用的数值一致。

## 二、逐文件哈希表

| 文件 | 作者 | 来源 | 许可 | SHA-256 | 改动/说明 |
|---|---|---|---|---|---|
| .gitattributes | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 872fd8696faa10e6b60ef128023d4f55082183a0ed9e7c94aee45f163dd56f97 | 新作 |
| .gitignore | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 5bd68af63187993f79bb746e0fd348aa9f359c77b47edbe0f6a31264f2821bcb | 新作 |
| Dockerfile | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 04ee7448df50e214a854c344682e4d8e86c7d8eb61d6ee6556a09bb2c55a3d60 | 新作 |
| README.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 85af003b92d0f515824af8fafdaf2c4579b5c1ab549d4c73716fb00a711b7d63 | 新作 |
| brief/feedback-r1.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 5348b3213911a1d345a54e1aa574b77c50133c3fdc0480469f5db633ef40864c | 新作 |
| brief/feedback-r2.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 8261334d9716e9aadc00efd86ffd0eb6833981195778e9c7e58ae1414e696aad | 新作 |
| brief/feedback-r3.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 394e6fb1cbbd01679b63e78fedee60afa3079c645a8f8643ee3c4941655968bf | 新作 |
| brief/task.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | a933f5ff0a8da3049f5d28a53768b1725f4e842df89bbcabf5c26528d0c7f19b | 新作 |
| mock-express/README.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 40c040a51487f3389763020d614e4573e3c6e51ec7e47d14c9070eab658087c5 | 新作 |
| mock-express/data/seed.json | Kestrel Works (AI-assisted) | tools/gen_seed.py --seed 13221 合成生成 | CC0-1.0 | 0c3645a0e25ce5f6cb3742a70c4c2b6a0cd91564e49ffc4204a8aab505ad17d2 | 合成数据，无真实面单/手机号/支付 |
| mock-express/package.json | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | ec46e76f5dd465653f0eefdaae8d85c197d9cf3fec60d3558d08d51486dfb308 | 新作 |
| mock-express/server.mjs | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 6cd272e8cc627e81b2ea861a5738ae9af98a62d9b7507ccf629702d50f5eb4b0 | 新作 |
| openapi.yaml | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 0fb447110862ec03e5ada265aa2f31d3081697d513366b8fa0b251c8ab6733b0 | 新作 |
| scripts/verify.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 4ef621c0ba41fcaccf5388b6cecb07717377bfcf9f719f302b550314a5b6befa | 新作 |
| scripts/verify.sh | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 5abcb9321d25fd8eee232d7f52759c8121c6a556a4495e25c8956d749c241f2f | 新作 |
| solution/.flutter-plugins | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | fad73a824e0969f3f3f6d40925cbaaaa8819edf750ef994d93a5286bed47e086 | 新作 |
| solution/.flutter-plugins-dependencies | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 7167b047141c3433cafed03ba2bbc4baa63fbe59748fad83a628d3678ed144d1 | 新作 |
| solution/README.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 06a9c9294684df95c9c33a620fd62266bb8ddc81b94b575fde58aa13da40abd6 | 新作 |
| solution/analysis_options.yaml | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | b78f215e9f365eb66771c8235482785b1972d8fffa62925be8e82975b6c93cbc | 新作 |
| solution/lib/data/api_client.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 118c7b7331e1d2c054dfee846f7d65dadb7bd97bf60b73fd15e5b04bf9e94886 | 新作 |
| solution/lib/data/local_store.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | b144c3c187aa513ce16d805a5cdcb6b21910164282d5095bfcc5372d36568042 | 新作 |
| solution/lib/data/models.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 65ba22a4bf89e939c34e241486ffb907203ea02c98485380092605a99e5e4a09 | 新作 |
| solution/lib/data/parcel_controller.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | e66eb377f485c6a507c2e6a5aaf8ea4bc35610eb940eda302f672074049ff3a8 | 新作 |
| solution/lib/data/sqlite_local_store.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 6e4df9cf484e6f89ac098756ec2228e0c195c93863ac1a4b6b237ddcb577e059 | 新作 |
| solution/lib/main.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | dde5e744e4c8d9e5f66bbbdde42ddac91fc859f4f760498e5c85db6972f97cb4 | 新作 |
| solution/lib/parcel_desk.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 3d898cc927f03f3f9fd52aa318189f5fc563df191ba8e07ee2f4f1b23645610c | 新作 |
| solution/lib/ui/parcel_app.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 268ecc01de5a855f2a24829cb164491b18cb061171a4fde7b187963c573aa4e1 | 新作 |
| solution/pubspec.lock | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | 287c2c68d65e0e595d0615f20960b124ba1fdd8a1e7c09e19e3dbfdf3b6357bf | 新作 |
| solution/pubspec.yaml | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | d390380d51cbb43fab3fa12f6e97a03b6298737d21e37de80c90d97011918139 | 新作 |
| solution/test/models_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包参考解 | CC-BY-4.0 | c96897a677f86fd2a89165754eec3cf0e161a92c7c6d67ecf82c7af33f8c4bbd | 新作 |
| tools/check_alt_b.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 1abc222a0ff6ef82218732fc583e43606dc7ed46be29127d373ce8b8782d7478 | 新作 |
| tools/check_mutants.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | d56a28d4e49fe1b686f3a8a21f5a0742c398423b27dcc25a60d860fca366c6d9 | 新作 |
| tools/check_package.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 98d617e0e1c0e786eca6dfb9409d79dc3c8f688b06d2c5a5408331f2f5af772d | 新作 |
| tools/check_provenance.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | cbe1bd7788142b1d4da6ed4e001ac9f1ce311a1eea2b85d82b5c2406d329a5a1 | 新作 |
| tools/check_workspace.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 282b28745c7273869917faefb4f444d75a460df21dcc8ce9f589e5686a84eaeb | 新作 |
| tools/gen_docs.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 608834f6cc001b4c4d07d67f45c5c22b984fbf26900b614d93bc838c16b3a51e | 新作 |
| tools/gen_seed.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 264ae921315604ff676492d2394ded46cdbe3bd8848e933c0acaeb284204d964 | 新作 |
| verification/alt_b/README.md | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 3b50a0d8c2c2b75f8af60370f3659d08d5df0402abfd9135e9d61ce951dde946 | 新作 |
| verification/alt_b/analysis_options.yaml | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | c96856d8d1f24a79ac98a3aff1a9a1d7e51d201b8130f5395e33efc6954b5626 | 新作 |
| verification/alt_b/lib/data/api_client.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 7fee9214886470230dad200c1c0ed049fa9959bbd4abcec4dd905e474c206aac | 新作 |
| verification/alt_b/lib/data/local_store.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 9f1bc834d2cd27006c6182a3e31c6c7d80c34991b8fea1d7ab37bfb9e14f4094 | 新作 |
| verification/alt_b/lib/data/models.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 522ff31ad17c305f61f51586a6d57b1e9f8479ddaa6b67bcc4ca73d246ca095a | 新作 |
| verification/alt_b/lib/data/parcel_controller.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | e22c5e4aa2af07ac46337810448b89f7428be2f75b4fbb41fda0dbed8424ffcb | 新作 |
| verification/alt_b/lib/data/sqlite_local_store.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 8f11d56c4842f9a652c317d38f78227c2ad6083b577d625c3810f05b296e6bc3 | 新作 |
| verification/alt_b/lib/main.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 55effb7b8bb39e7008943435075e2a44905d5dfd268e5bff5883019111529a46 | 新作 |
| verification/alt_b/lib/parcel_desk.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 19ca962d1e41d6d7870239efae1701223984198ff4a08985d333ed1ecd4f3083 | 新作 |
| verification/alt_b/lib/ui/parcel_app.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 79a9474796a0dc88bb7a630729a9d6a0600e78bc39328a7df717e440e35e6bfe | 新作 |
| verification/alt_b/pubspec.yaml | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | 3bcd87cb7e3bf86c0d6daa1813d0efd064161a5bd0b2db1519193b35a219683c | 新作 |
| verification/alt_b/test/models_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交） | CC-BY-4.0 | dbaa2a2de646b09dbeebf107a629833ffaa98f8fa87da29c05b07d5e7348ec14 | 新作 |
| verifier/.flutter-plugins | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | fad73a824e0969f3f3f6d40925cbaaaa8819edf750ef994d93a5286bed47e086 | 新作 |
| verifier/.flutter-plugins-dependencies | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 30f64f2d999747c8666fd1140a399663e8f3e47aa546154faf8a69f80007bd5d | 新作 |
| verifier/REVIEW.md | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | f6d92a08771dc0d3640696add096c911e793688b2647f17187ade52ff732aad7 | 新作 |
| verifier/oracle.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | d9b4b6e44f3c40f4fb73bb464ff371647fde834aba1e2ff19c684d16332eadd8 | 新作 |
| verifier/pubspec.lock | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 66e19b40c29113c6295ef6612ee1344765f1ec98f71d07a41508a7254c6bf7c7 | 新作 |
| verifier/pubspec.yaml | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | b17f602b794b5c8f07abd0537513c62f7339c2a0be6296838c96874644713aa9 | 新作 |
| verifier/replay.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | b6da3edd48445a0f623a9c765af98638ec72ff6a456d381dc33c07fb7373540e | 新作 |
| verifier/run.py | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 330ccbf159a7b4653db407acbf03c0e88f6fd716be53518e41c57de8262fd73f | 新作 |
| verifier/run.sh | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 19aebecf5645351f24865ed00907f521c02165e2ad1c6f5d08fb3f38208b4886 | 新作 |
| verifier/test/intake_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | d9b0a4c9a1d462fad203b884c620d9f60d80dce3a9ee2f9056b418e029d9d0b6 | 新作 |
| verifier/test/pickup_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 2394acdd8926c97145b24094f7ffce6e6290d7a84bea5075205985f4c008aa57 | 新作 |
| verifier/test/regression_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 0aef13758fbe4fb87648da18b01bd3ed5214e2312fdfb9a8990113ef639597ac | 新作 |
| verifier/test/search_paging_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | ad3f47e677b1f3141aeb00860c5e7c5a16da26fb6e5bbcc33bda3466c33212a2 | 新作 |
| verifier/test/session_cache_test.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | 0d61d0cd89af50ae87f2b83f92991dca2382a7ddc4939a8576498c775653a9f0 | 新作 |
| verifier/test/support/fake_backend.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | baa8439eeb1526b5f4219743b5f8e99c3b7b41b710bd0d2445dff396bdd41452 | 新作 |
| verifier/test/support/harness.dart | Kestrel Works (AI-assisted) | 原创；pid 22234 题包 | CC-BY-4.0 | acf8eba062d750e83ccd42da98c297d6ca6231274d392573a45226dda65ec543 | 新作 |
| workspace/.flutter-plugins | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | fad73a824e0969f3f3f6d40925cbaaaa8819edf750ef994d93a5286bed47e086 | 新作 |
| workspace/.flutter-plugins-dependencies | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | fcbebe06768380822f96cd3efc46202e8f9a3ff1ac2186bb1906c14a5118545d | 新作 |
| workspace/README.md | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | f3706c630b5f0b0225cef06a40baefdf55b2f611fc2862db03790209ce3618bf | 新作 |
| workspace/analysis_options.yaml | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | c96856d8d1f24a79ac98a3aff1a9a1d7e51d201b8130f5395e33efc6954b5626 | 新作 |
| workspace/lib/data/api_client.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 7fee9214886470230dad200c1c0ed049fa9959bbd4abcec4dd905e474c206aac | 新作 |
| workspace/lib/data/local_store.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 9f1bc834d2cd27006c6182a3e31c6c7d80c34991b8fea1d7ab37bfb9e14f4094 | 新作 |
| workspace/lib/data/models.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 522ff31ad17c305f61f51586a6d57b1e9f8479ddaa6b67bcc4ca73d246ca095a | 新作 |
| workspace/lib/data/parcel_controller.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 6425c05aa2a6529c67056a69e86e5449426bd96111b925471df5eeccdbe3f67b | 新作 |
| workspace/lib/data/sqlite_local_store.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 8f11d56c4842f9a652c317d38f78227c2ad6083b577d625c3810f05b296e6bc3 | 新作 |
| workspace/lib/main.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 55effb7b8bb39e7008943435075e2a44905d5dfd268e5bff5883019111529a46 | 新作 |
| workspace/lib/parcel_desk.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 19ca962d1e41d6d7870239efae1701223984198ff4a08985d333ed1ecd4f3083 | 新作 |
| workspace/lib/ui/parcel_app.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 4c68b7399e1e344d5535cb4e7a89ce2aef3c623f4aedf6c80c2bebdd6a984fed | 新作 |
| workspace/pubspec.lock | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 287c2c68d65e0e595d0615f20960b124ba1fdd8a1e7c09e19e3dbfdf3b6357bf | 新作 |
| workspace/pubspec.yaml | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | 3bcd87cb7e3bf86c0d6daa1813d0efd064161a5bd0b2db1519193b35a219683c | 新作 |
| workspace/test/demo_smoke_test.dart | Kestrel Works (AI-assisted) | 原创；由 solution 派生为初始缺陷版（内存演示） | CC-BY-4.0 | fa71a9e8c4a19de55079269488cc03790e030c6e8643a80eab49ef199e5c28d0 | 新作 |

## 三、依赖与构建环境来源

- Flutter 3.24.5 / Dart 3.5.4：官方 stable 发布包（Windows zip SHA-256 与官方 releases_windows.json 一致；验证用 SDK 未复制进仓库）。
- mock-express：零第三方依赖的 Node.js 18+ ESM 服务，原创。
- verifier：Flutter widget 测试（package:http 的 MockClient 测试替身）+ Python 3.9+ 标准库回放/oracle，原创。
- Dockerfile 仅声明测试镜像（Flutter 3.24.5 镜像 + Python/Node），未在本机构建；Android APK 与 API 35 模拟器不在已执行证据范围。

## 四、自检

    python tools/check_provenance.py

预期输出 PROVENANCE_OK 并列出表内每个文件的哈希校验结果。

## 五、改动记录

- 新作首版：题目说明、初始 workspace、参考解、独立 verifier、mock 服务、seed 工具、证据日志。
- 不包含：真实客户生产数据、平台密钥、第三方付费素材。
