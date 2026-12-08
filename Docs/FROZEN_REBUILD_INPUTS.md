# 从 Git/LFS 恢复冻结重建输入

`RebuildSource/FrozenRuntime` 是新工程的冻结重建输入，不进入最终 Unity runtime 目录。它补上了原先远端 clone 仍需私下索取 LegacyPrivate/BackupBundle 的缺口。

包内精确白名单：311 个冻结 Lua、全部 42,748 个原 runtime 文件（含原 meta）、原 JSON adapter、原 AGPL LICENSE/第三方 notice，以及仅包含这些文件的过滤 inventory。43,063 条目的原字节逐 SHA256 记录；runtime 本体 2,928,044,895 bytes，包内未压缩总计 2,943,426,304 bytes。原全量 private inventory 不公开，历史 blend/私密文档/凭据/SDK/Unity 缓存不在包内。

311 Lua 和 adapter/license 在 `ReviewCode` 中另有可直接审查的原字节镜像，校验器也核对其 SHA。这个镜像不是修改规则入口；冻结输入不改，已证实的兼容修复在新工程 Tools 中独立适配。现包括 storage compatibility 和 combat-camp compatibility，不覆盖冻结 311 原 preload。

归档为确定性排序 tar→gzip(level1,mtime0)，切为 25 个最多 64MiB 的 `.part`，总压缩 1,658,807,130 bytes。目录 `.gitattributes` 把块文件纳入 Git LFS，并禁用原字节文本换行转换。必须先正规恢复 LFS；指针、缺块或 SHA 不符都会明确失败。

## 恢复与准备

```sh
python3 Tools/delivery_frozen_inputs.py --verify
# 恢复到一个全新空目录，绝不覆盖已有原件：
python3 Tools/delivery_frozen_inputs.py --restore /absolute/new-input-root/LegacyPrivate
```

恢复得到既有 42 步工具所需的 `LegacyPublish/{scripts,assets}` 和 `BackupBundle/{TRANSFER_MANIFEST.json,LegacySource/tests/campaign-v1/json.lua}`。过滤 inventory 只有白名单文件名，并记录原交接 inventory 的 hash 作为来源关联。每个 tar entry 限制普通文件、精确白名单路径、无重复、无绝对路径/越界/链接，落盘时再次逐 SHA 校验。

普通 clone 若 sibling `LegacyPrivate` 完全不存在，原一键 `python3 Tools/delivery_prepare.py --prepare` 会先从包恢复，再跑同一个 42 步合同。若该目录已经存在，工具保留它并按原规则校验，不合并或静默覆盖不同原件。

仍需正常安装的开发工具：固定 Unity 2022.3.62f1c1、Lua 5.4.8、clang、Git LFS、Node 和正规官方 Maker SDK 的固定 Res.pak（Night/render preset 提取用）、原 IBL 公开精确下载入口。SDK 来源/哈希和下载工具另有证据；本包没有把官方 SDK 或 cube 伪装成用户原创分发。工具依赖与包缓存不等同于缺失游戏规则/素材。Blender 不参与 42 步 runtime 恢复。

## 隔离证明入口

```sh
python3 Tools/delivery_prepare.py --prepare --frozen-input-isolation \
  --output Docs/validation/delivery-frozen-input-rebuild.json
```

此模式只复制当前公开工作树输入，创建独立 sibling `FrozenInputRebuild-*`，不复制 .git、Generated/Imported/Resources/Library。子进程由 macOS sandbox 拒读原 Game、原 LegacyPrivate、Handoff，唯一游戏原件来自复制的 Git/LFS 冻结包；Toolchain/固定官方 SDK 保留开发工具身份。它不是已提交版本的 fresh clone；最终 checkpoint 后仍须按 M7 重新执行真正 Git clone。

runtime 字体是未修改的 Fusion Pixel 2026.02.27；其内嵌 name 记录明确 OFL-1.1 和官方许可证 URL。仓库另附 `Docs/licenses/FusionPixel-OFL.txt`（官方固定 gitBlob 原文）和 `delivery-font-license.json` 的字体字节/许可对应。它不是用户原创字体，也不笼统归为 AGPL。

原项目 LICENSE/notice 保留原文，历史旧 notice 的“活动规则入口”描述仅作归属证据，不代表新 Unity 项目调用路径。原包文本敏感形态扫描 0 命中，未扫描凭据目录，也没有复制私密章节。最终公开推送仍由 root 在整体授权范围内统一处理，本工具无 commit/push。
