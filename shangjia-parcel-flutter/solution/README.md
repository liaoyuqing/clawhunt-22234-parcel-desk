# solution — 南禾驿站值守台参考解

Flutter (Dart 3.5.4 / Flutter 3.24.5) 的包裹入库取件台参考实现。

## 结构

- lib/data/models.dart：Parcel / PendingOp 等数据模型
- lib/data/api_client.dart：HTTP 客户端（列表游标分页、ETag/304、令牌刷新、入库、取件、If-Match 更新）
- lib/data/parcel_controller.dart：请求代数、单飞刷新、去重、幂等键与草稿持久化、未知结果先查后补
- lib/data/sqlite_local_store.dart：SQLite KV 持久化（应用运行时）
- lib/ui/parcel_app.dart：Material 3 界面（搜索、状态筛选、扫码入库、格口、取件核销、详情）
- test/：参考解自带冒烟测试

## 运行

    flutter pub get
    flutter test
    flutter run --dart-define=API_BASE=...

API_BASE 指向 mock-express 服务。Android 模拟器访问宿主机使用模拟器约定别名，不在文档写死 IP。

## 说明

- 验证器位于上级 verifier/，只通过语义控件、HTTP 记录与 JSON 断言。
- 本目录的 tests 为参考解自身冒烟测试，不代替独立 verifier。
