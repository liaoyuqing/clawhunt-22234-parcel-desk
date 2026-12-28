#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate PROVENANCE.md (hash table) and MANIFEST.md from the tree."""
import hashlib
import os


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as fh:
        for chunk in iter(lambda: fh.read(65536), b''):
            h.update(chunk)
    return h.hexdigest()


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    skip_dirs = {'.dart_tool', 'build', '.git', 'logs', '__pycache__', 'node_modules', '.idea'}
    files = []
    for base, dirs, names in os.walk(root):
        dirs[:] = [d for d in dirs if d not in skip_dirs]
        rel_base = os.path.relpath(base, root).replace('\\', '/')
        if rel_base == 'verification':
            # Only the alternate correct implementation is source and gets hashed;
            # verification logs and reports are run products and are excluded.
            dirs[:] = [d for d in dirs if d == 'alt_b']
            continue
        for n in names:
            if n.endswith(('.pyc', '.pyo')) or n in ('MANIFEST.md', 'PROVENANCE.md', '.flutter-plugins', '.flutter-plugins-dependencies', '.packages'):
                continue
            rel = os.path.relpath(os.path.join(base, n), root).replace('\\', '/')
            files.append(rel)
    files.sort()

    def license_for(rel):
        if rel.endswith('seed.json'):
            return 'CC0-1.0'
        return 'CC-BY-4.0'

    def source_for(rel):
        if rel.endswith('seed.json'):
            return 'tools/gen_seed.py --seed 13221 合成生成'
        if rel.startswith('verification/alt_b/'):
            return '原创；pid 22234 第二正确实现 alt_b（ValueNotifier 快照状态 + 单文档缓存/待提交）'
        if rel.startswith('workspace/'):
            return '原创；由 solution 派生为初始缺陷版（内存演示）'
        if rel.startswith('solution/'):
            return '原创；pid 22234 题包参考解'
        return '原创；pid 22234 题包'

    rows = []
    for rel in files:
        path = os.path.join(root, rel)
        digest = sha256(path)
        note = '新作' if not rel.endswith('seed.json') else '合成数据，无真实面单/手机号/支付'
        rows.append('| ' + rel + ' | Kestrel Works (AI-assisted) | ' + source_for(rel) + ' | ' +
                    license_for(rel) + ' | ' + digest + ' | ' + note + ' |')

    prov = []
    prov.append('# PROVENANCE.md · 来源与授权说明')
    prov.append('')
    prov.append('本文件逐文件记录 shangjia-parcel-flutter 题包（pid 22234，《上架》南禾驿站包裹入库取件台）的作者、来源、许可、SHA-256 与改动。')
    prov.append('')
    prov.append('## 一、权利与合规声明')
    prov.append('')
    prov.append('- 题面、三轮反馈、OpenAPI 契约、初始工程、参考解、独立 verifier、mock 服务与工具脚本均为本题包原创（AI 辅助编写，作者署 Kestrel Works）。')
    prov.append('- 数据由 tools/gen_seed.py --seed 13221 确定性生成：4 个虚构站点、3 名虚构值守员、96 件虚构包裹与 64 个格口；全部为合成数据，无真实面单、生产数据、手机号、支付信息、有效凭证或个人隐私，不接真实快递系统。')
    prov.append('- 无第三方代码或素材被复制进仓库；依赖只在 pubspec 中声明并由各自许可证覆盖，不随题包再分发：Flutter/Dart（BSD-3-Clause）、http（BSD-3-Clause）、path（BSD-3-Clause）、flutter_lints（BSD-3-Clause）、sqflite（BSD 系，以包内 LICENSE 为准）、Node.js（MIT）、Python（PSF-2.0）。')
    prov.append('- 原创内容许可：文本与代码为 CC-BY-4.0，合成数据为 CC0-1.0；作者明确授权用于 AI 模型训练与评测、改写加工及再分发。')
    prov.append('- 说明：本包是真实来源的合成题包，不冒称来自任何真实客户生产项目；未使用或包含任何平台密钥、授权头或真实客户隐私。')
    prov.append('- 自引用规则：PROVENANCE.md 与 MANIFEST.md 本身不列入哈希表（避免循环依赖）；verification/ 下的实测日志与报告是运行产物，不由本表固定哈希（verification/alt_b/ 为第二正确实现源码，已纳入哈希表）；日志内容与正文引用的数值一致。')
    prov.append('')
    prov.append('## 二、逐文件哈希表')
    prov.append('')
    prov.append('| 文件 | 作者 | 来源 | 许可 | SHA-256 | 改动/说明 |')
    prov.append('|---|---|---|---|---|---|')
    prov.extend(rows)
    prov.append('')
    prov.append('## 三、依赖与构建环境来源')
    prov.append('')
    prov.append('- Flutter 3.24.5 / Dart 3.5.4：官方 stable 发布包（Windows zip SHA-256 与官方 releases_windows.json 一致；验证用 SDK 未复制进仓库）。')
    prov.append('- mock-express：零第三方依赖的 Node.js 18+ ESM 服务，原创。')
    prov.append('- verifier：Flutter widget 测试（package:http 的 MockClient 测试替身）+ Python 3.9+ 标准库回放/oracle，原创。')
    prov.append('- Dockerfile 仅声明测试镜像（Flutter 3.24.5 镜像 + Python/Node），未在本机构建；Android APK 与 API 35 模拟器不在已执行证据范围。')
    prov.append('')
    prov.append('## 四、自检')
    prov.append('')
    prov.append('    python tools/check_provenance.py')
    prov.append('')
    prov.append('预期输出 PROVENANCE_OK 并列出表内每个文件的哈希校验结果。')
    prov.append('')
    prov.append('## 五、改动记录')
    prov.append('')
    prov.append('- 新作首版：题目说明、初始 workspace、参考解、独立 verifier、mock 服务、seed 工具、证据日志。')
    prov.append('- 不包含：真实客户生产数据、平台密钥、第三方付费素材。')
    prov.append('')
    with open(os.path.join(root, 'PROVENANCE.md'), 'w', encoding='utf-8', newline='\n') as fh:
        fh.write('\n'.join(prov))

    manifest_rows = []
    for rel in sorted(files + ['PROVENANCE.md']):
        path = os.path.join(root, rel)
        manifest_rows.append('| ' + rel + ' | ' + str(os.path.getsize(path)) + ' | ' + sha256(path) + ' |')
    man = []
    man.append('# MANIFEST.md · 题包清单')
    man.append('')
    man.append('本清单列出除 MANIFEST.md 自身与运行产物（verification/、mock-express/logs/、构建缓存）外的全部文件；PROVENANCE.md 为先生成文件，已包含其哈希。')
    man.append('')
    man.append('| 文件 | 字节 | SHA-256 |')
    man.append('|---|---:|---|')
    man.extend(manifest_rows)
    man.append('')
    man.append('文件总数（含 PROVENANCE.md）：' + str(len(manifest_rows)))
    man.append('')
    with open(os.path.join(root, 'MANIFEST.md'), 'w', encoding='utf-8', newline='\n') as fh:
        fh.write('\n'.join(man))
    print('DOCS_OK files=' + str(len(manifest_rows)))


if __name__ == '__main__':
    main()